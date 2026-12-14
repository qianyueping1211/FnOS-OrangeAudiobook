#include "local_player.h"
#include "orange_api.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_http_client.h"
#include "esp_crt_bundle.h"
#include "esp_heap_caps.h"
#include "esp_log.h"
#include <math.h>
#include "driver/i2c_master.h"
#include "bsp/esp-bsp.h"
#include "esp_codec_dev.h"

#define MINIMP3_ONLY_MP3
#define MINIMP3_IMPLEMENTATION
#include "minimp3.h"

static const char *TAG = "local_ply";

static esp_codec_dev_handle_t s_spk = NULL;
static esp_codec_dev_handle_t s_mic = NULL;
static TaskHandle_t s_task = NULL;
static local_player_end_cb_t s_on_end = NULL;

static volatile bool s_stop_req = false;
static volatile bool s_paused = false;
static volatile bool s_playing = false;
static volatile int  s_volume = 85;
static volatile int  s_pos_sec = 0;

static char s_play_url[640] = "";

#define MP3_INBUF_SIZE  (16 * 1024)

static int map_es8311_vol(int vol_0_100) {
    if (vol_0_100 <= 0) return 0;
    if (vol_0_100 > 100) vol_0_100 = 100;
    // ES8311 DAC gain is logarithmic; map UI 1..100% to audible 55..100
    return 55 + (vol_0_100 * 45) / 100;
}

static void player_task(void *arg) {
    uint8_t *inbuf = heap_caps_malloc(MP3_INBUF_SIZE, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    int16_t *pcm   = heap_caps_malloc(MINIMP3_MAX_SAMPLES_PER_FRAME * sizeof(int16_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    mp3dec_t *dec  = heap_caps_malloc(sizeof(mp3dec_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);

    if (!inbuf || !pcm || !dec) {
        ESP_LOGE(TAG, "OOM allocating MP3 buffers");
        goto cleanup;
    }
    mp3dec_init(dec);

    esp_http_client_config_t cfg = {
        .url = s_play_url,
        .method = HTTP_METHOD_GET,
        .timeout_ms = 12000,
        .buffer_size = 4096,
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
    esp_http_client_fetch_headers(cli);
    int status = esp_http_client_get_status_code(cli);
    if (status < 200 || status >= 300) {
        ESP_LOGE(TAG, "Stream HTTP status=%d", status);
        esp_http_client_close(cli);
        esp_http_client_cleanup(cli);
        goto cleanup;
    }

    s_playing = true;
    s_pos_sec = 0;
    size_t buffered = 0;
    bool codec_opened = false;
    int64_t total_samples = 0;
    int cur_hz = 44100;
    bool natural_eof = false;
    bool id3_checked = false;

    while (!s_stop_req) {
        if (s_paused) {
            vTaskDelay(pdMS_TO_TICKS(50));
            continue;
        }
        if (buffered < MP3_INBUF_SIZE / 2) {
            int r = esp_http_client_read(cli, (char *)(inbuf + buffered), MP3_INBUF_SIZE - buffered);
            if (r > 0) {
                buffered += (size_t)r;
            } else if (r == 0) {
                if (buffered == 0) {
                    natural_eof = true;
                    break;
                }
            } else {
                ESP_LOGW(TAG, "HTTP read error %d", r);
                break;
            }
        }

        // Skip large ID3v2 header (e.g. 200KB+ embedded cover art) cleanly before minimp3
        if (!id3_checked && buffered >= 10) {
            id3_checked = true;
            if (inbuf[0] == 'I' && inbuf[1] == 'D' && inbuf[2] == '3') {
                size_t tag_sz = 10 + (size_t)(((inbuf[6] & 0x7F) << 21) | ((inbuf[7] & 0x7F) << 14) |
                                              ((inbuf[8] & 0x7F) << 7)  |  (inbuf[9] & 0x7F));
                ESP_LOGI(TAG, "Skipping ID3v2 tag (%u bytes)", (unsigned)tag_sz);
                while (tag_sz > 0 && !s_stop_req) {
                    if (buffered > 0) {
                        size_t drop = buffered < tag_sz ? buffered : tag_sz;
                        buffered -= drop;
                        if (buffered > 0) memmove(inbuf, inbuf + drop, buffered);
                        tag_sz -= drop;
                    } else {
                        int want = tag_sz > MP3_INBUF_SIZE ? MP3_INBUF_SIZE : (int)tag_sz;
                        int r = esp_http_client_read(cli, (char *)inbuf, want);
                        if (r <= 0) break;
                        tag_sz -= (size_t)r;
                    }
                }
                continue;
            }
        }

        mp3dec_frame_info_t info = {0};
        int samples = mp3dec_decode_frame(dec, inbuf, (int)buffered, pcm, &info);
        if (info.frame_bytes > 0) {
            buffered -= (size_t)info.frame_bytes;
            if (buffered > 0) memmove(inbuf, inbuf + info.frame_bytes, buffered);
        } else if (buffered >= MP3_INBUF_SIZE) {
            buffered = 0;
        }

        if (samples > 0 && s_spk) {
            if (!codec_opened) {
                cur_hz = info.hz > 0 ? info.hz : 44100;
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
                int pk = 0;
                for (int i = 0; i < samples; i++) {
                    int a = pcm[i] < 0 ? -pcm[i] : pcm[i];
                    if (a > pk) pk = a;
                }
                ESP_LOGI(TAG, "Codec open(%d): %d Hz, src_ch=%d -> stereo, vol=%d, pk=%d",
                         (int)oe, cur_hz, info.channels, (int)s_volume, pk);
            }
            if (info.channels == 1) {
                // In-place mono -> stereo expansion (pcm has MINIMP3_MAX_SAMPLES_PER_FRAME = 2304 int16s)
                for (int i = samples - 1; i >= 0; i--) {
                    int16_t v = pcm[i];
                    pcm[i * 2] = v;
                    pcm[i * 2 + 1] = v;
                }
            }
            size_t bytes = (size_t)samples * 2 * sizeof(int16_t);
            esp_codec_dev_write(s_spk, pcm, bytes);
            total_samples += samples;
            s_pos_sec = (int)(total_samples / cur_hz);
        }
        vTaskDelay(pdMS_TO_TICKS(1));
    }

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
    free(pcm);
    free(dec);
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
        // Set ALDO1 = 3300 mV (code 28 = 0x1C), enable ALDO1 (bit 0 of 0x90)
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

    // Use Waveshare official BSP audio codec init (full-duplex I2S_NUM_1 STD mode for ES8311 + ES7210)
    s_spk = bsp_audio_codec_speaker_init();
    s_mic = bsp_audio_codec_microphone_init();

    if (s_spk) {
        // Startup chime (180ms 880Hz) to verify speaker path immediately on boot
        esp_codec_dev_sample_info_t fs = {
            .bits_per_sample = 16,
            .channel = 2,
            .sample_rate = 16000,
        };
        if (esp_codec_dev_open(s_spk, &fs) == ESP_OK) {
            esp_codec_dev_set_out_mute(s_spk, false);
            esp_codec_dev_set_out_vol(s_spk, s_volume);
            int16_t buf[320 * 2]; // 20ms stereo @ 16kHz
            for (int c = 0; c < 9; c++) {
                for (int i = 0; i < 320; i++) {
                    int n = c * 320 + i;
                    float env = (n < 160) ? (n / 160.0f) : ((n > 2720) ? ((2880 - n) / 160.0f) : 1.0f);
                    int16_t v = (int16_t)(16000.0f * env * sinf(2.0f * 3.14159265f * 880.0f * n / 16000.0f));
                    buf[i * 2] = v;
                    buf[i * 2 + 1] = v;
                }
                esp_codec_dev_write(s_spk, buf, sizeof(buf));
            }
            esp_codec_dev_close(s_spk);
        }
    }

    ESP_LOGI(TAG, "Audio BSP init ready (spk=%p mic=%p)", s_spk, s_mic);
    return (s_spk && s_mic) ? ESP_OK : ESP_FAIL;
}

esp_err_t local_player_play(const char *url) {
    local_player_stop();
    if (!url || !url[0]) return ESP_ERR_INVALID_ARG;
    strncpy(s_play_url, url, sizeof(s_play_url) - 1);
    s_play_url[sizeof(s_play_url) - 1] = '\0';
    s_stop_req = false;
    s_paused = false;
    BaseType_t ok = xTaskCreatePinnedToCore(player_task, "mp3_play", 24576, NULL, 3, &s_task, 1);
    return (ok == pdPASS) ? ESP_OK : ESP_FAIL;
}

void local_player_pause(void) { s_paused = true; }
void local_player_resume(void) { s_paused = false; }

void local_player_stop(void) {
    if (s_task) {
        s_stop_req = true;
        s_paused = false;
        for (int i = 0; i < 60 && s_task != NULL; i++) {
            vTaskDelay(pdMS_TO_TICKS(50));
        }
    }
    s_playing = false;
}

void local_player_set_volume(int vol_0_100) {
    if (vol_0_100 < 0) vol_0_100 = 0;
    if (vol_0_100 > 100) vol_0_100 = 100;
    s_volume = vol_0_100;
    if (s_spk) esp_codec_dev_set_out_vol(s_spk, map_es8311_vol(s_volume));
}

bool local_player_is_playing(void) { return s_playing && !s_paused; }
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
    }
}
