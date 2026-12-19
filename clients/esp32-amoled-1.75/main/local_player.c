#include "local_player.h"
#include "orange_api.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "freertos/idf_additions.h"
#include "esp_http_client.h"
#include "esp_crt_bundle.h"
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "driver/i2c_master.h"
#include "bsp/esp-bsp.h"
#include "esp_codec_dev.h"
#include "esp_audio_dec_default.h"
#include "esp_audio_simple_dec.h"
#include "esp_audio_simple_dec_default.h"

static const char *TAG = "local_ply";

static esp_codec_dev_handle_t s_spk = NULL;
static esp_codec_dev_handle_t s_mic = NULL;
static TaskHandle_t s_task = NULL;
static local_player_end_cb_t s_on_end = NULL;

static volatile bool s_stop_req = false;
static volatile bool s_paused = false;
static volatile bool s_playing = false;
static volatile bool s_need_reopen = false;
static volatile int  s_volume = 85;
static volatile int  s_pos_sec = 0;
static volatile int  s_start_sec = 0;
static volatile int  s_dur_sec = 0;

static char s_play_url[640] = "";

#define STREAM_RING_SIZE    (256 * 1024)
#define STREAM_INBUF_SIZE   (16 * 1024)
#define STREAM_OUTBUF_SIZE  (16 * 1024)

typedef struct {
    uint8_t *data;
    size_t   size;
    volatile size_t head;
    volatile size_t tail;
    volatile bool   ready;
    volatile bool   eof;
    volatile bool   net_done;
    esp_audio_simple_dec_type_t dec_type;
    int      base_pos_sec;
} stream_ring_t;

static inline size_t rb_avail(const stream_ring_t *rb) {
    size_t h = rb->head, t = rb->tail;
    return (h >= t) ? (h - t) : (rb->size - t + h);
}

static inline size_t rb_free(const stream_ring_t *rb) {
    return rb->size - 1 - rb_avail(rb);
}

static size_t rb_write(stream_ring_t *rb, const uint8_t *src, size_t len) {
    size_t sp = rb_free(rb);
    if (len > sp) len = sp;
    if (len == 0) return 0;
    size_t h = rb->head;
    size_t first = rb->size - h;
    if (first > len) first = len;
    memcpy(rb->data + h, src, first);
    if (len > first) memcpy(rb->data, src + first, len - first);
    __sync_synchronize();
    rb->head = (h + len) % rb->size;
    return len;
}

static size_t rb_read(stream_ring_t *rb, uint8_t *dst, size_t len) {
    size_t av = rb_avail(rb);
    if (len > av) len = av;
    if (len == 0) return 0;
    size_t t = rb->tail;
    size_t first = rb->size - t;
    if (first > len) first = len;
    memcpy(dst, rb->data + t, first);
    if (len > first) memcpy(dst + first, rb->data, len - first);
    __sync_synchronize();
    rb->tail = (t + len) % rb->size;
    return len;
}

static int map_es8311_vol(int vol_0_100) {
    if (vol_0_100 <= 0) return 0;
    if (vol_0_100 > 100) vol_0_100 = 100;
    // ES8311 DAC is logarithmic: 58..92 gives loud, clear speech while staying below NS4150B clipping
    return 58 + (vol_0_100 * 34) / 100;
}

// Soft-knee peak limiter above +/-24000 (~-2.7 dBFS): preserves full speech loudness while preventing 1W speaker clipping
static inline int16_t soft_limit_sample(int16_t s) {
    if (s > 24000)  return (int16_t)(24000 + ((s - 24000) >> 2));
    if (s < -24000) return (int16_t)(-24000 + ((s + 24000) >> 2));
    return s;
}

static esp_audio_simple_dec_type_t detect_audio_type(const uint8_t *buf, size_t len) {
    if (len >= 8 && memcmp(buf + 4, "ftyp", 4) == 0) {
        return ESP_AUDIO_SIMPLE_DEC_TYPE_M4A;
    }
    if (len >= 4 && memcmp(buf, "fLaC", 4) == 0) {
        return ESP_AUDIO_SIMPLE_DEC_TYPE_FLAC;
    }
    if (len >= 4 && memcmp(buf, "RIFF", 4) == 0) {
        return ESP_AUDIO_SIMPLE_DEC_TYPE_WAV;
    }
    if (len >= 4 && memcmp(buf, "OggS", 4) == 0) {
        return ESP_AUDIO_SIMPLE_DEC_TYPE_OGG;
    }
    if (len >= 2 && buf[0] == 0xFF && (buf[1] & 0xF6) == 0xF0) {
        return ESP_AUDIO_SIMPLE_DEC_TYPE_AAC;
    }
    return ESP_AUDIO_SIMPLE_DEC_TYPE_MP3;
}

// Core 0 HTTP producer: fills 256KB PSRAM ring buffer & auto-reconnects on Wi-Fi timeout
static void net_reader_task(void *arg) {
    stream_ring_t *rb = (stream_ring_t *)arg;
    uint8_t *tmp = heap_caps_malloc(4096, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!tmp) {
        rb->eof = true;
        rb->net_done = true;
        vTaskDelete(NULL);
        return;
    }

    esp_http_client_config_t cfg = {
        .url = s_play_url,
        .method = HTTP_METHOD_GET,
        .timeout_ms = 6000,
        .buffer_size = 4096,
        .buffer_size_tx = 2048,
        .user_agent = "Mozilla/5.0 (OrangeAudiobook-ESP32)",
        .crt_bundle_attach = esp_crt_bundle_attach,
    };
    esp_http_client_handle_t cli = esp_http_client_init(&cfg);
    if (!cli) {
        free(tmp);
        rb->eof = true;
        rb->net_done = true;
        vTaskDelete(NULL);
        return;
    }

    const char *tok = orange_api_get_token();
    if (tok && tok[0]) {
        char auth[560];
        snprintf(auth, sizeof(auth), "Bearer %s", tok);
        esp_http_client_set_header(cli, "Authorization", auth);
    }

    if (esp_http_client_open(cli, 0) != ESP_OK) {
        ESP_LOGE(TAG, "HTTP open failed");
        goto net_done;
    }
    int64_t content_len = esp_http_client_fetch_headers(cli);
    int status = esp_http_client_get_status_code(cli);
    if (status < 200 || status >= 300) {
        ESP_LOGE(TAG, "Stream HTTP status=%d", status);
        goto net_done;
    }

    // Probe initial 4KB to detect container/codec
    size_t probed = 0;
    while (probed < 4096 && !s_stop_req) {
        int r = esp_http_client_read(cli, (char *)(tmp + probed), 4096 - probed);
        if (r > 0) probed += (size_t)r;
        else break;
    }
    if (probed < 16 || s_stop_req) {
        ESP_LOGW(TAG, "Stream too short (%u bytes)", (unsigned)probed);
        goto net_done;
    }

    rb->dec_type = detect_audio_type(tmp, probed);
    ESP_LOGI(TAG, "Detected stream codec: %s (first 4=%02x %02x %02x %02x len=%lld)",
             esp_audio_simple_dec_get_name(rb->dec_type), tmp[0], tmp[1], tmp[2], tmp[3], (long long)content_len);

    int64_t bytes_pos = (int64_t)probed;
    bool seeked = false;
    if (rb->dec_type == ESP_AUDIO_SIMPLE_DEC_TYPE_MP3 && content_len > 65536) {
        int64_t audio_start = 0;
        if (probed >= 10 && tmp[0] == 'I' && tmp[1] == 'D' && tmp[2] == '3') {
            audio_start = 10 + (((int64_t)(tmp[6] & 0x7F) << 21) | ((int64_t)(tmp[7] & 0x7F) << 14) |
                                ((int64_t)(tmp[8] & 0x7F) << 7) | (int64_t)(tmp[9] & 0x7F));
            if (audio_start >= content_len - 4096) audio_start = 0;
        }
        int64_t audio_bytes = content_len - audio_start;
        int64_t byte_off = audio_start;
        int want_pos = 0;
        if (s_start_sec > 3 && s_dur_sec > 0) {
            byte_off = audio_start + (audio_bytes * (int64_t)s_start_sec) / (int64_t)s_dur_sec;
            want_pos = s_start_sec;
        }
        if (byte_off > content_len - 4096) byte_off = content_len - 4096;
        // Always Range-jump past large ID3v2 cover art (100KB-300KB) or to resume timestamp!
        if (byte_off > 4096) {
            esp_http_client_close(cli);
            char range_hdr[64];
            snprintf(range_hdr, sizeof(range_hdr), "bytes=%lld-", (long long)byte_off);
            esp_http_client_set_header(cli, "Range", range_hdr);
            if (esp_http_client_open(cli, 0) == ESP_OK) {
                esp_http_client_fetch_headers(cli);
                int rstatus = esp_http_client_get_status_code(cli);
                if (rstatus == 206 || rstatus == 200) {
                    rb->base_pos_sec = (rstatus == 206) ? want_pos : 0;
                    bytes_pos = (rstatus == 206) ? byte_off : 0;
                    seeked = true;
                    ESP_LOGI(TAG, "MP3 Range jump to %ds (%s, id3=%lld) status=%d",
                             rb->base_pos_sec, range_hdr, (long long)audio_start, rstatus);
                }
            }
        }
    }

    // If Range-jump landed mid-frame on MP3, scan to first valid 0xFF 0xE0 sync word so decoder never stalls
    if (seeked && rb->dec_type == ESP_AUDIO_SIMPLE_DEC_TYPE_MP3) {
        size_t sbuf = 0;
        while (sbuf < 4096 && !s_stop_req) {
            int r = esp_http_client_read(cli, (char *)(tmp + sbuf), 4096 - sbuf);
            if (r > 0) sbuf += (size_t)r;
            else break;
        }
        size_t sync_off = 0;
        for (size_t i = 0; i + 3 < sbuf; i++) {
            if (tmp[i] == 0xFF && (tmp[i + 1] & 0xE0) == 0xE0 &&
                ((tmp[i + 1] & 0x18) != 0x08) && ((tmp[i + 1] & 0x06) != 0x00) &&
                ((tmp[i + 2] & 0xF0) != 0xF0) && ((tmp[i + 2] & 0x0C) != 0x0C)) {
                sync_off = i;
                break;
            }
        }
        if (sbuf > sync_off) {
            rb_write(rb, tmp + sync_off, sbuf - sync_off);
        }
        bytes_pos += (int64_t)sbuf;
    } else if (!seeked) {
        rb_write(rb, tmp, probed);
    }
    __sync_synchronize();
    rb->ready = true;

    int retries = 0;
    while (!s_stop_req) {
        if (rb_free(rb) < 4096) {
            vTaskDelay(pdMS_TO_TICKS(15));
            continue;
        }
        int r = esp_http_client_read(cli, (char *)tmp, 4096);
        if (r > 0) {
            retries = 0;
            size_t off = 0;
            while (off < (size_t)r && !s_stop_req) {
                size_t w = rb_write(rb, tmp + off, (size_t)r - off);
                if (w > 0) off += w;
                else vTaskDelay(pdMS_TO_TICKS(10));
            }
            bytes_pos += r;
        } else if (r == 0 && (content_len <= 0 || bytes_pos >= content_len)) {
            break; // Clean EOF
        } else {
            // Transient Wi-Fi stall/timeout: reconnect from exact byte offset using Range
            if (s_stop_req || content_len <= 0 || bytes_pos >= content_len || ++retries > 4) {
                ESP_LOGW(TAG, "HTTP stream ended/err r=%d pos=%lld/%lld retries=%d",
                         r, (long long)bytes_pos, (long long)content_len, retries);
                break;
            }
            ESP_LOGW(TAG, "HTTP read retry %d at byte %lld/%lld", retries, (long long)bytes_pos, (long long)content_len);
            esp_http_client_close(cli);
            vTaskDelay(pdMS_TO_TICKS(150));
            char range_hdr[64];
            snprintf(range_hdr, sizeof(range_hdr), "bytes=%lld-", (long long)bytes_pos);
            esp_http_client_set_header(cli, "Range", range_hdr);
            if (esp_http_client_open(cli, 0) != ESP_OK) continue;
            esp_http_client_fetch_headers(cli);
            int rs = esp_http_client_get_status_code(cli);
            if (rs != 206) break;
        }
    }

net_done:
    esp_http_client_close(cli);
    esp_http_client_cleanup(cli);
    free(tmp);
    __sync_synchronize();
    rb->eof = true;
    rb->net_done = true;
    vTaskDelete(NULL);
}

static void player_task(void *arg) {
    uint8_t *inbuf      = heap_caps_malloc(STREAM_INBUF_SIZE, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    size_t   out_cap    = STREAM_OUTBUF_SIZE;
    uint8_t *outbuf     = heap_caps_malloc(out_cap, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    size_t   stereo_cap = STREAM_OUTBUF_SIZE * 2;
    int16_t *stereo_buf = heap_caps_malloc(stereo_cap, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    stream_ring_t *rb   = heap_caps_calloc(1, sizeof(stream_ring_t), MALLOC_CAP_INTERNAL | MALLOC_CAP_8BIT);
    if (rb) {
        rb->size = STREAM_RING_SIZE;
        rb->data = heap_caps_malloc(STREAM_RING_SIZE, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    }

    if (!inbuf || !outbuf || !stereo_buf || !rb || !rb->data) {
        ESP_LOGE(TAG, "OOM allocating audio buffers");
        goto cleanup;
    }

    // Spawn HTTP producer on Core 0 (Wi-Fi core, internal SRAM stack) so Core 1 audio decode/I2S NEVER blocks on network!
    if (xTaskCreatePinnedToCore(net_reader_task, "audio_net", 5120, rb, 4, NULL, 0) != pdPASS) {
        ESP_LOGE(TAG, "Failed to spawn audio_net");
        rb->net_done = true;
        goto cleanup;
    }

    while (!rb->ready && !rb->eof && !s_stop_req) {
        vTaskDelay(pdMS_TO_TICKS(15));
    }
    if (!rb->ready || s_stop_req) {
        goto cleanup;
    }

    esp_audio_simple_dec_type_t dec_type = rb->dec_type;
    int base_pos_sec = rb->base_pos_sec;

    esp_audio_simple_dec_cfg_t dec_cfg = {
        .dec_type = dec_type,
        .dec_cfg = NULL,
        .cfg_size = 0,
        .use_frame_dec = false,
    };
    esp_audio_simple_dec_handle_t dec = NULL;
    if (esp_audio_simple_dec_open(&dec_cfg, &dec) != ESP_AUDIO_ERR_OK || !dec) {
        ESP_LOGE(TAG, "Failed to open simple decoder (%s)", esp_audio_simple_dec_get_name(dec_type));
        goto cleanup;
    }

    s_playing = true;
    int target_skip_sec = (base_pos_sec == 0 && s_start_sec > 3) ? s_start_sec : 0;
    s_pos_sec = (base_pos_sec > 0) ? base_pos_sec : target_skip_sec;
    bool codec_opened = false;
    bool info_loaded = false;
    int64_t total_samples = 0;
    int cur_hz = 44100;
    int cur_ch = 2;
    bool natural_eof = false;
    size_t buffered = 0;
    size_t rd_off = 0;
    int zero_decode_streak = 0;

    while (!s_stop_req) {
        if (s_paused) {
            vTaskDelay(pdMS_TO_TICKS(30));
            continue;
        }
        size_t avail = buffered - rd_off;
        if (rd_off > 0 && (avail == 0 || rd_off >= STREAM_INBUF_SIZE / 2)) {
            if (avail > 0) memmove(inbuf, inbuf + rd_off, avail);
            buffered = avail;
            rd_off = 0;
        }
        if (buffered < STREAM_INBUF_SIZE) {
            size_t got = rb_read(rb, inbuf + buffered, STREAM_INBUF_SIZE - buffered);
            if (got > 0) buffered += got;
        }
        avail = buffered - rd_off;
        bool ring_eof = rb->eof && (rb_avail(rb) == 0);
        if (avail == 0) {
            if (ring_eof) {
                natural_eof = true;
                break;
            }
            vTaskDelay(pdMS_TO_TICKS(10));
            continue;
        }

        esp_audio_simple_dec_raw_t raw = {
            .buffer = inbuf + rd_off,
            .len = (uint32_t)avail,
            .eos = ring_eof,
            .consumed = 0,
            .frame_recover = ESP_AUDIO_SIMPLE_DEC_RECOVERY_PLC,
        };
        esp_audio_simple_dec_out_t out = {
            .buffer = outbuf,
            .len = (uint32_t)out_cap,
            .needed_size = 0,
            .decoded_size = 0,
        };

        esp_audio_err_t derr = esp_audio_simple_dec_process(dec, &raw, &out);
        if (derr == ESP_AUDIO_ERR_BUFF_NOT_ENOUGH && out.needed_size > out_cap) {
            uint8_t *nb = heap_caps_realloc(outbuf, out.needed_size, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
            if (!nb) break;
            outbuf = nb;
            out_cap = out.needed_size;
            if (out_cap * 2 > stereo_cap) {
                int16_t *ns = heap_caps_realloc(stereo_buf, out_cap * 2, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
                if (!ns) break;
                stereo_buf = ns;
                stereo_cap = out_cap * 2;
            }
            out.buffer = outbuf;
            out.len = (uint32_t)out_cap;
            derr = esp_audio_simple_dec_process(dec, &raw, &out);
        }

        if (raw.consumed > 0) {
            rd_off += raw.consumed;
            if (rd_off >= buffered) {
                rd_off = 0;
                buffered = 0;
            }
        } else if (derr != ESP_AUDIO_ERR_OK) {
            if (ring_eof) {
                natural_eof = true;
                break;
            }
            // Skip stalled/corrupt bytes instead of spinning silently forever
            if (avail >= 4096) {
                rd_off += 128;
                if (rd_off >= buffered) { rd_off = 0; buffered = 0; }
            } else {
                vTaskDelay(pdMS_TO_TICKS(10));
            }
        } else if (ring_eof && out.decoded_size == 0) {
            natural_eof = true;
            break;
        }

        if (out.decoded_size > 0 && s_spk) {
            zero_decode_streak = 0;
            if (!info_loaded) {
                esp_audio_simple_dec_info_t info = {0};
                if (esp_audio_simple_dec_get_info(dec, &info) == ESP_AUDIO_ERR_OK && info.sample_rate > 0) {
                    cur_hz = (int)info.sample_rate;
                    cur_ch = info.channel > 0 ? (int)info.channel : 2;
                }
                info_loaded = true;
            }
            size_t frame_samples = (cur_ch == 1)
                ? (out.decoded_size / sizeof(int16_t))
                : (out.decoded_size / (2 * sizeof(int16_t)));

            // Fast-forward skip for container formats (M4A/FLAC/OGG) where HTTP Range seek isn't possible
            if (target_skip_sec > 0 && total_samples + (int64_t)frame_samples < (int64_t)target_skip_sec * cur_hz) {
                total_samples += (int64_t)frame_samples;
                continue;
            }

            if (!codec_opened || s_need_reopen) {
                esp_codec_dev_sample_info_t fs = {
                    .bits_per_sample = 16,
                    .channel = 2,
                    .sample_rate = cur_hz,
                };
                if (s_mic) esp_codec_dev_close(s_mic);
                esp_codec_dev_close(s_spk);
                esp_err_t oe = esp_codec_dev_open(s_spk, &fs);
                esp_codec_dev_set_out_mute(s_spk, false);
                esp_codec_dev_set_out_vol(s_spk, map_es8311_vol(s_volume));
                codec_opened = true;
                s_need_reopen = false;
                ESP_LOGI(TAG, "Codec open(%d): %s %d Hz, ch=%d -> stereo, vol=%d (skip=%ds)",
                         (int)oe, esp_audio_simple_dec_get_name(dec_type), cur_hz, cur_ch, (int)s_volume, target_skip_sec);
            }

            if (cur_ch == 1) {
                const int16_t *src = (const int16_t *)outbuf;
                for (size_t i = 0; i < frame_samples; i++) {
                    int16_t s = soft_limit_sample(src[i]);
                    stereo_buf[i * 2]     = s;
                    stereo_buf[i * 2 + 1] = s;
                }
                esp_codec_dev_write(s_spk, stereo_buf, frame_samples * 2 * sizeof(int16_t));
                total_samples += (int64_t)frame_samples;
            } else {
                size_t total_i16 = out.decoded_size / sizeof(int16_t);
                int16_t *pcm = (int16_t *)outbuf;
                for (size_t i = 0; i < total_i16; i++) {
                    pcm[i] = soft_limit_sample(pcm[i]);
                }
                esp_codec_dev_write(s_spk, outbuf, out.decoded_size);
                total_samples += (int64_t)frame_samples;
            }
            s_pos_sec = base_pos_sec + (int)(total_samples / cur_hz);
        } else {
            if (!codec_opened && ++zero_decode_streak > 400) {
                ESP_LOGW(TAG, "No decoded PCM after 400 iterations, aborting silent stream");
                break;
            }
            vTaskDelay(pdMS_TO_TICKS(1));
        }
    }

    esp_audio_simple_dec_close(dec);
    if (codec_opened && s_spk) {
        esp_codec_dev_close(s_spk);
    }

    s_playing = false;
    if (natural_eof && total_samples > 0 && !s_stop_req && s_on_end) {
        s_on_end();
    }

cleanup:
    if (rb) {
        s_stop_req = true;
        for (int i = 0; i < 400 && !rb->net_done; i++) {
            vTaskDelay(pdMS_TO_TICKS(20));
        }
        free(rb->data);
        free(rb);
    }
    free(inbuf);
    free(outbuf);
    free(stereo_buf);
    s_playing = false;
    s_task = NULL;
    vTaskDelete(NULL);
}

static void ensure_axp2101_audio_power(void) {
    // Schematic: AXP2101 (0x34) ALDO1 powers A3V3 -> ES8311 AVDD & ES7210 VDDP/VDDD/VDDA/VDDM
    i2c_master_bus_handle_t bus = bsp_i2c_get_handle();
    if (!bus) return;
    i2c_device_config_t dev_cfg = {
        .dev_addr_length = I2C_ADDR_BIT_LEN_7,
        .device_address = 0x34,
        .scl_speed_hz = 100000,
    };
    i2c_master_dev_handle_t dev = NULL;
    if (i2c_master_bus_add_device(bus, &dev_cfg, &dev) != ESP_OK || !dev) return;

    uint8_t r03 = 0, r90 = 0, r92 = 0;
    uint8_t reg;
    reg = 0x03; esp_err_t e0 = i2c_master_transmit_receive(dev, &reg, 1, &r03, 1, 100);
    reg = 0x90; esp_err_t e1 = i2c_master_transmit_receive(dev, &reg, 1, &r90, 1, 100);
    reg = 0x92; esp_err_t e2 = i2c_master_transmit_receive(dev, &reg, 1, &r92, 1, 100);
    ESP_LOGI(TAG, "AXP2101 before: id=0x%02x(%d) r90=0x%02x(%d) r92=0x%02x(%d) ALDO1=%dmV",
             r03, (int)e0, r90, (int)e1, r92, (int)e2, 500 + (r92 & 0x1F) * 100);

    if (e1 == ESP_OK && e2 == ESP_OK) {
        uint8_t w92[2] = { 0x92, (uint8_t)((r92 & 0xE0) | 0x1C) };
        uint8_t w90[2] = { 0x90, (uint8_t)(r90 | 0x01) };
        i2c_master_transmit(dev, w92, 2, 100);
        i2c_master_transmit(dev, w90, 2, 100);
        reg = 0x90; i2c_master_transmit_receive(dev, &reg, 1, &r90, 1, 100);
        reg = 0x92; i2c_master_transmit_receive(dev, &reg, 1, &r92, 1, 100);
        ESP_LOGI(TAG, "AXP2101 after:  r90=0x%02x r92=0x%02x ALDO1=%dmV en=%d",
                 r90, r92, 500 + (r92 & 0x1F) * 100, (r90 & 0x01));
    }
    i2c_master_bus_rm_device(dev);
    vTaskDelay(pdMS_TO_TICKS(20));
}

esp_err_t local_player_init(local_player_end_cb_t on_end) {
    s_on_end = on_end;
    esp_audio_dec_register_default();
    esp_audio_simple_dec_register_default();

    bsp_i2c_init();
    ensure_axp2101_audio_power();

    // Waveshare ESP32-S3-Touch-AMOLED-1.75C exact audio pinout:
    // MCLK = GPIO 16 (differs from non-C 1.75 which uses GPIO 42!), BCLK=9, WS=45, DOUT=8, DIN=10, PA=46
    i2s_std_config_t i2s_cfg = {
        .clk_cfg = I2S_STD_CLK_DEFAULT_CONFIG(16000),
        .slot_cfg = I2S_STD_PHILIP_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_16BIT, I2S_SLOT_MODE_STEREO),
        .gpio_cfg = {
            .mclk = GPIO_NUM_16,
            .bclk = BSP_I2S_SCLK,
            .ws   = BSP_I2S_LCLK,
            .dout = BSP_I2S_DOUT,
            .din  = BSP_I2S_DSIN,
            .invert_flags = { .mclk_inv = false, .bclk_inv = false, .ws_inv = false },
        },
    };
    i2s_cfg.clk_cfg.mclk_multiple = I2S_MCLK_MULTIPLE_256;
    bsp_audio_init(&i2s_cfg);

    s_spk = bsp_audio_codec_speaker_init();
    s_mic = bsp_audio_codec_microphone_init();

    if (s_spk) {
        esp_codec_dev_sample_info_t fs = {
            .bits_per_sample = 16,
            .channel = 2,
            .sample_rate = 16000,
        };
        if (esp_codec_dev_open(s_spk, &fs) == ESP_OK) {
            esp_codec_dev_set_out_mute(s_spk, false);
            esp_codec_dev_set_out_vol(s_spk, map_es8311_vol(s_volume));
            int16_t buf[320 * 2];
            for (int c = 0; c < 6; c++) {
                for (int i = 0; i < 320; i++) {
                    int n = c * 320 + i;
                    float env = (n < 160) ? (n / 160.0f) : ((n > 1760) ? ((1920 - n) / 160.0f) : 1.0f);
                    int16_t v = (int16_t)(12000.0f * env * sinf(2.0f * 3.14159265f * 880.0f * n / 16000.0f));
                    buf[i * 2] = v;
                    buf[i * 2 + 1] = v;
                }
                esp_codec_dev_write(s_spk, buf, sizeof(buf));
            }
            esp_codec_dev_close(s_spk);
        }
    }

    ESP_LOGI(TAG, "Audio BSP + esp_audio_simple_dec (MP3/M4A/AAC/FLAC/WAV) ready");
    return (s_spk && s_mic) ? ESP_OK : ESP_FAIL;
}

esp_err_t local_player_play_at(const char *url, int start_sec, int dur_sec) {
    local_player_stop();
    if (!url || !url[0]) return ESP_ERR_INVALID_ARG;
    strncpy(s_play_url, url, sizeof(s_play_url) - 1);
    s_play_url[sizeof(s_play_url) - 1] = '\0';
    s_start_sec = start_sec > 0 ? start_sec : 0;
    s_dur_sec = dur_sec > 0 ? dur_sec : 0;
    s_stop_req = false;
    s_paused = false;
    // Allocate 28KB decoder task stack in 8MB PSRAM; priority 6 (above LVGL) prevents I2S underrun stutter!
    BaseType_t ok = xTaskCreatePinnedToCoreWithCaps(
        player_task, "audio_play", 28672, NULL, 6, &s_task, 1, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (ok != pdPASS) {
        ESP_LOGE(TAG, "xTaskCreate audio_play failed (free_int=%u free_psram=%u)",
                 (unsigned)heap_caps_get_free_size(MALLOC_CAP_INTERNAL),
                 (unsigned)heap_caps_get_free_size(MALLOC_CAP_SPIRAM));
    }
    return (ok == pdPASS) ? ESP_OK : ESP_FAIL;
}

esp_err_t local_player_play(const char *url) {
    return local_player_play_at(url, 0, 0);
}

void local_player_pause(void) {
    s_paused = true;
    if (s_spk) esp_codec_dev_set_out_mute(s_spk, true);
}

void local_player_resume(void) {
    if (s_spk) {
        esp_codec_dev_set_out_mute(s_spk, false);
        esp_codec_dev_set_out_vol(s_spk, map_es8311_vol(s_volume));
    }
    s_paused = false;
}

void local_player_stop(void) {
    if (s_task) {
        s_stop_req = true;
        s_paused = false;
        if (s_spk) esp_codec_dev_set_out_mute(s_spk, true);
        for (int i = 0; i < 120 && s_task != NULL; i++) {
            vTaskDelay(pdMS_TO_TICKS(15));
        }
    }
    s_playing = false;
    s_pos_sec = 0;
}

void local_player_set_volume(int vol_0_100) {
    if (vol_0_100 < 0) vol_0_100 = 0;
    if (vol_0_100 > 100) vol_0_100 = 100;
    s_volume = vol_0_100;
    if (s_spk) esp_codec_dev_set_out_vol(s_spk, map_es8311_vol(s_volume));
}

bool local_player_is_playing(void) { return s_playing && !s_paused; }
bool local_player_is_active(void)  { return s_task != NULL; }
int  local_player_get_position_sec(void) { return s_pos_sec; }

esp_codec_dev_handle_t local_player_get_mic_handle(void) { return s_mic; }
esp_codec_dev_handle_t local_player_get_spk_handle(void) { return s_spk; }

void local_player_mic_clock_acquire(bool enable) {
    if (!s_spk) return;
    if (enable) {
        esp_codec_dev_close(s_spk);
        esp_codec_dev_set_out_mute(s_spk, true);
        esp_codec_dev_sample_info_t fs = {
            .sample_rate = 16000,
            .channel = 2,
            .bits_per_sample = 16,
        };
        esp_codec_dev_open(s_spk, &fs);
    } else {
        esp_codec_dev_close(s_spk);
        esp_codec_dev_set_out_mute(s_spk, false);
        s_need_reopen = true;
    }
}
