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

#define STREAM_INBUF_SIZE   (32 * 1024)
#define STREAM_OUTBUF_SIZE  (16 * 1024)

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

static void player_task(void *arg) {
    uint8_t *inbuf     = heap_caps_malloc(STREAM_INBUF_SIZE, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    size_t   out_cap   = STREAM_OUTBUF_SIZE;
    uint8_t *outbuf    = heap_caps_malloc(out_cap, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    size_t   stereo_cap = STREAM_OUTBUF_SIZE * 2;
    int16_t *stereo_buf = heap_caps_malloc(stereo_cap, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);

    if (!inbuf || !outbuf || !stereo_buf) {
        ESP_LOGE(TAG, "OOM allocating audio buffers");
        goto cleanup;
    }

    esp_http_client_config_t cfg = {
        .url = s_play_url,
        .method = HTTP_METHOD_GET,
        .timeout_ms = 5000,
        .buffer_size = 8192,
        .buffer_size_tx = 2048,
        .user_agent = "Mozilla/5.0 (OrangeAudiobook-ESP32)",
        .crt_bundle_attach = esp_crt_bundle_attach,
    };
    esp_http_client_handle_t cli = esp_http_client_init(&cfg);
    if (!cli) goto cleanup;

    const char *tok = orange_api_get_token();
    if (tok && tok[0]) {
        char auth[560];
        snprintf(auth, sizeof(auth), "Bearer %s", tok);
        esp_http_client_set_header(cli, "Authorization", auth);
    }

    if (esp_http_client_open(cli, 0) != ESP_OK) {
        ESP_LOGE(TAG, "HTTP open failed");
        esp_http_client_cleanup(cli);
        goto cleanup;
    }
    int64_t content_len = esp_http_client_fetch_headers(cli);
    int status = esp_http_client_get_status_code(cli);
    if (status < 200 || status >= 300) {
        ESP_LOGE(TAG, "Stream HTTP status=%d", status);
        esp_http_client_close(cli);
        esp_http_client_cleanup(cli);
        goto cleanup;
    }

    // Read initial probe bytes to detect container/codec (M4A, MP3, FLAC, WAV, OGG, AAC)
    size_t buffered = 0;
    bool http_eof = false;
    while (buffered < 4096 && !s_stop_req) {
        int r = esp_http_client_read(cli, (char *)(inbuf + buffered), 4096 - buffered);
        if (r > 0) {
            buffered += (size_t)r;
        } else {
            http_eof = true;
            break;
        }
    }
    if (buffered < 16 || s_stop_req) {
        ESP_LOGW(TAG, "Stream too short (%u bytes)", (unsigned)buffered);
        esp_http_client_close(cli);
        esp_http_client_cleanup(cli);
        goto cleanup;
    }

    esp_audio_simple_dec_type_t dec_type = detect_audio_type(inbuf, buffered);
    ESP_LOGI(TAG, "Detected stream codec: %s (first 4=%02x %02x %02x %02x len=%lld)",
             esp_audio_simple_dec_get_name(dec_type), inbuf[0], inbuf[1], inbuf[2], inbuf[3], (long long)content_len);

    // Byte-range seek for MP3 when resuming from saved timestamp (skips ID3 & jumps to target frame)
    int base_pos_sec = 0;
    if (dec_type == ESP_AUDIO_SIMPLE_DEC_TYPE_MP3 && s_start_sec > 3 && s_dur_sec > 0 && content_len > 65536) {
        int64_t audio_start = 0;
        if (buffered >= 10 && inbuf[0] == 'I' && inbuf[1] == 'D' && inbuf[2] == '3') {
            audio_start = 10 + (((int64_t)(inbuf[6] & 0x7F) << 21) | ((int64_t)(inbuf[7] & 0x7F) << 14) |
                                ((int64_t)(inbuf[8] & 0x7F) << 7) | (int64_t)(inbuf[9] & 0x7F));
            if (audio_start >= content_len - 4096) audio_start = 0;
        }
        int64_t audio_bytes = content_len - audio_start;
        int64_t byte_off = audio_start + (audio_bytes * (int64_t)s_start_sec) / (int64_t)s_dur_sec;
        if (byte_off > content_len - 4096) byte_off = content_len - 4096;
        if (byte_off > 4096) {
            esp_http_client_close(cli);
            char range_hdr[64];
            snprintf(range_hdr, sizeof(range_hdr), "bytes=%lld-", (long long)byte_off);
            esp_http_client_set_header(cli, "Range", range_hdr);
            if (esp_http_client_open(cli, 0) == ESP_OK) {
                esp_http_client_fetch_headers(cli);
                int rstatus = esp_http_client_get_status_code(cli);
                if (rstatus == 206 || rstatus == 200) {
                    buffered = 0;
                    http_eof = false;
                    base_pos_sec = (rstatus == 206) ? s_start_sec : 0;
                    ESP_LOGI(TAG, "MP3 Range seek to %ds (%s) status=%d", base_pos_sec, range_hdr, rstatus);
                }
            }
        }
    }

    esp_audio_simple_dec_cfg_t dec_cfg = {
        .dec_type = dec_type,
        .dec_cfg = NULL,
        .cfg_size = 0,
        .use_frame_dec = false,
    };
    esp_audio_simple_dec_handle_t dec = NULL;
    if (esp_audio_simple_dec_open(&dec_cfg, &dec) != ESP_AUDIO_ERR_OK || !dec) {
        ESP_LOGE(TAG, "Failed to open simple decoder (%s)", esp_audio_simple_dec_get_name(dec_type));
        esp_http_client_close(cli);
        esp_http_client_cleanup(cli);
        goto cleanup;
    }

    s_playing = true;
    s_pos_sec = base_pos_sec;
    bool codec_opened = false;
    int64_t total_samples = 0;
    int cur_hz = 44100;
    int cur_ch = 2;
    bool natural_eof = false;
    size_t rd_off = 0; // Read cursor to avoid per-frame PSRAM memmove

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
        if (!http_eof && (buffered - rd_off) < STREAM_INBUF_SIZE / 2 && buffered < STREAM_INBUF_SIZE) {
            int r = esp_http_client_read(cli, (char *)(inbuf + buffered), STREAM_INBUF_SIZE - buffered);
            if (r > 0) {
                buffered += (size_t)r;
            } else if (r == 0) {
                http_eof = true;
            } else {
                ESP_LOGW(TAG, "HTTP read error %d", r);
                http_eof = true;
            }
        }
        avail = buffered - rd_off;
        if (avail == 0 && http_eof) {
            natural_eof = true;
            break;
        }

        esp_audio_simple_dec_raw_t raw = {
            .buffer = inbuf + rd_off,
            .len = (uint32_t)avail,
            .eos = http_eof,
            .consumed = 0,
            .frame_recover = ESP_AUDIO_SIMPLE_DEC_RECOVERY_NONE,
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
            if (http_eof) {
                natural_eof = true;
                break;
            }
            if (avail >= STREAM_INBUF_SIZE) {
                rd_off = 0;
                buffered = 0;
            }
        } else if (http_eof && out.decoded_size == 0) {
            natural_eof = true;
            break;
        }

        if (out.decoded_size > 0 && s_spk) {
            if (!codec_opened || s_need_reopen) {
                esp_audio_simple_dec_info_t info = {0};
                if (esp_audio_simple_dec_get_info(dec, &info) == ESP_AUDIO_ERR_OK && info.sample_rate > 0) {
                    cur_hz = (int)info.sample_rate;
                    cur_ch = info.channel > 0 ? (int)info.channel : 2;
                }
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
                ESP_LOGI(TAG, "Codec open(%d): %s %d Hz, ch=%d -> stereo, vol=%d",
                         (int)oe, esp_audio_simple_dec_get_name(dec_type), cur_hz, cur_ch, (int)s_volume);
            }

            if (cur_ch == 1) {
                size_t samples = out.decoded_size / sizeof(int16_t);
                const int16_t *src = (const int16_t *)outbuf;
                for (size_t i = 0; i < samples; i++) {
                    int16_t s = soft_limit_sample(src[i]);
                    stereo_buf[i * 2]     = s;
                    stereo_buf[i * 2 + 1] = s;
                }
                esp_codec_dev_write(s_spk, stereo_buf, samples * 2 * sizeof(int16_t));
                total_samples += (int64_t)samples;
            } else {
                size_t total_i16 = out.decoded_size / sizeof(int16_t);
                int16_t *pcm = (int16_t *)outbuf;
                for (size_t i = 0; i < total_i16; i++) {
                    pcm[i] = soft_limit_sample(pcm[i]);
                }
                esp_codec_dev_write(s_spk, outbuf, out.decoded_size);
                total_samples += (int64_t)(out.decoded_size / (2 * sizeof(int16_t)));
            }
            s_pos_sec = base_pos_sec + (int)(total_samples / cur_hz);
        } else {
            vTaskDelay(pdMS_TO_TICKS(1));
        }
    }

    esp_audio_simple_dec_close(dec);
    if (codec_opened && s_spk) {
        esp_codec_dev_close(s_spk);
    }
    esp_http_client_close(cli);
    esp_http_client_cleanup(cli);

    s_playing = false;
    if (natural_eof && total_samples > 0 && !s_stop_req && s_on_end) {
        s_on_end();
    }

cleanup:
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
