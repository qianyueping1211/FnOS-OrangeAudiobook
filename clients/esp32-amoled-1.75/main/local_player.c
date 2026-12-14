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
#include "bsp/esp-bsp.h"
#include "esp_codec_dev.h"
#include "esp_codec_dev_defaults.h"
#include "driver/i2s_std.h"
#include "driver/i2s_tdm.h"

#define MINIMP3_ONLY_MP3
#define MINIMP3_IMPLEMENTATION
#include "minimp3.h"

static const char *TAG = "local_ply";

static esp_codec_dev_handle_t s_spk = NULL;
static esp_codec_dev_handle_t s_mic = NULL;
static i2s_chan_handle_t s_i2s_tx = NULL;
static i2s_chan_handle_t s_i2s_rx = NULL;
static const audio_codec_data_if_t *s_data_if = NULL;
static TaskHandle_t s_task = NULL;
static local_player_end_cb_t s_on_end = NULL;

static volatile bool s_stop_req = false;
static volatile bool s_paused = false;
static volatile bool s_playing = false;
static volatile int  s_volume = 85;
static volatile int  s_pos_sec = 0;

static char s_play_url[640] = "";

#define MP3_INBUF_SIZE  (16 * 1024)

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
                esp_codec_dev_open(s_spk, &fs);
                esp_codec_dev_set_out_mute(s_spk, false);
                esp_codec_dev_set_out_vol(s_spk, s_volume);
                codec_opened = true;
                ESP_LOGI(TAG, "Codec open: %d Hz, src_ch=%d -> stereo", cur_hz, info.channels);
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
    if (natural_eof && !s_stop_req && s_on_end) {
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

esp_err_t local_player_init(local_player_end_cb_t on_end) {
    s_on_end = on_end;
    bsp_i2c_init();

    // Waveshare ESP32-S3-Touch-AMOLED-1.75 official voice config:
    // I2S1 TX = STD 2ch (ES8311), I2S1 RX = TDM 4-slot (ES7210: MIC1/MIC3/MIC2/MIC4)
    i2s_chan_config_t chan_cfg = I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_1, I2S_ROLE_MASTER);
    chan_cfg.auto_clear = true;
    ESP_ERROR_CHECK(i2s_new_channel(&chan_cfg, &s_i2s_tx, &s_i2s_rx));

    i2s_std_config_t tx_cfg = {
        .clk_cfg = I2S_STD_CLK_DEFAULT_CONFIG(16000),
        .slot_cfg = I2S_STD_PHILIP_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_16BIT, I2S_SLOT_MODE_STEREO),
        .gpio_cfg = {
            .mclk = BSP_I2S_MCLK,
            .bclk = BSP_I2S_SCLK,
            .ws = BSP_I2S_LCLK,
            .dout = BSP_I2S_DOUT,
            .din = I2S_GPIO_UNUSED,
            .invert_flags = { .mclk_inv = false, .bclk_inv = false, .ws_inv = false },
        },
    };
    tx_cfg.clk_cfg.mclk_multiple = I2S_MCLK_MULTIPLE_256;

    i2s_tdm_config_t rx_cfg = {
        .clk_cfg = I2S_TDM_CLK_DEFAULT_CONFIG(16000),
        .slot_cfg = I2S_TDM_PHILIP_SLOT_DEFAULT_CONFIG(
            I2S_DATA_BIT_WIDTH_16BIT,
            I2S_SLOT_MODE_STEREO,
            I2S_TDM_SLOT0 | I2S_TDM_SLOT1 | I2S_TDM_SLOT2 | I2S_TDM_SLOT3),
        .gpio_cfg = {
            .mclk = BSP_I2S_MCLK,
            .bclk = BSP_I2S_SCLK,
            .ws = BSP_I2S_LCLK,
            .dout = I2S_GPIO_UNUSED,
            .din = BSP_I2S_DSIN,
            .invert_flags = { .mclk_inv = false, .bclk_inv = false, .ws_inv = false },
        },
    };
    rx_cfg.clk_cfg.mclk_multiple = I2S_MCLK_MULTIPLE_256;
    rx_cfg.clk_cfg.bclk_div = 8;
    rx_cfg.slot_cfg.total_slot = 4;

    ESP_ERROR_CHECK(i2s_channel_init_std_mode(s_i2s_tx, &tx_cfg));
    ESP_ERROR_CHECK(i2s_channel_init_tdm_mode(s_i2s_rx, &rx_cfg));
    ESP_ERROR_CHECK(i2s_channel_enable(s_i2s_tx));
    ESP_ERROR_CHECK(i2s_channel_enable(s_i2s_rx));

    audio_codec_i2s_cfg_t i2s_cfg = {
        .port = I2S_NUM_1,
        .rx_handle = s_i2s_rx,
        .tx_handle = s_i2s_tx,
    };
    s_data_if = audio_codec_new_i2s_data(&i2s_cfg);

    // ES8311 Speaker
    const audio_codec_gpio_if_t *gpio_if = audio_codec_new_gpio();
    audio_codec_i2c_cfg_t spk_i2c = {
        .port = BSP_I2C_NUM,
        .addr = ES8311_CODEC_DEFAULT_ADDR,
        .bus_handle = bsp_i2c_get_handle(),
    };
    const audio_codec_ctrl_if_t *spk_ctrl = audio_codec_new_i2c_ctrl(&spk_i2c);
    esp_codec_dev_hw_gain_t gain = { .pa_voltage = 5.0, .codec_dac_voltage = 3.3 };
    es8311_codec_cfg_t es8311_cfg = {
        .ctrl_if = spk_ctrl,
        .gpio_if = gpio_if,
        .codec_mode = ESP_CODEC_DEV_WORK_MODE_DAC,
        .pa_pin = BSP_POWER_AMP_IO,
        .pa_reverted = false,
        .master_mode = false,
        .use_mclk = true,
        .digital_mic = false,
        .hw_gain = gain,
    };
    const audio_codec_if_t *es8311_if = es8311_codec_new(&es8311_cfg);
    esp_codec_dev_cfg_t spk_dev_cfg = {
        .dev_type = ESP_CODEC_DEV_TYPE_OUT,
        .codec_if = es8311_if,
        .data_if = s_data_if,
    };
    s_spk = esp_codec_dev_new(&spk_dev_cfg);
    if (s_spk) esp_codec_dev_set_out_vol(s_spk, s_volume);

    // ES7210 4-slot TDM Microphone (MIC1 + MIC2 + MIC3 ref -> enables TDM mode!)
    audio_codec_i2c_cfg_t mic_i2c = {
        .port = BSP_I2C_NUM,
        .addr = ES7210_CODEC_DEFAULT_ADDR,
        .bus_handle = bsp_i2c_get_handle(),
    };
    const audio_codec_ctrl_if_t *mic_ctrl = audio_codec_new_i2c_ctrl(&mic_i2c);
    es7210_codec_cfg_t es7210_cfg = {
        .ctrl_if = mic_ctrl,
        .mic_selected = ES7210_SEL_MIC1 | ES7210_SEL_MIC2 | ES7210_SEL_MIC3,
    };
    const audio_codec_if_t *es7210_if = es7210_codec_new(&es7210_cfg);
    esp_codec_dev_cfg_t mic_dev_cfg = {
        .dev_type = ESP_CODEC_DEV_TYPE_IN,
        .codec_if = es7210_if,
        .data_if = s_data_if,
    };
    s_mic = esp_codec_dev_new(&mic_dev_cfg);

    ESP_LOGI(TAG, "Audio TX-STD (ES8311) + RX-TDM (ES7210) ready");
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
    if (s_spk) esp_codec_dev_set_out_vol(s_spk, s_volume);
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
