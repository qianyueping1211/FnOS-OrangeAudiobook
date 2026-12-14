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

#define MINIMP3_ONLY_MP3
#define MINIMP3_IMPLEMENTATION
#include "minimp3.h"

static const char *TAG = "local_ply";

static esp_codec_dev_handle_t s_spk = NULL;
static TaskHandle_t s_task = NULL;
static local_player_end_cb_t s_on_end = NULL;

static volatile bool s_stop_req = false;
static volatile bool s_paused = false;
static volatile bool s_playing = false;
static volatile int  s_volume = 65;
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
                    .channel = info.channels > 0 ? info.channels : 2,
                    .sample_rate = cur_hz,
                };
                esp_codec_dev_open(s_spk, &fs);
                esp_codec_dev_set_out_vol(s_spk, s_volume);
                codec_opened = true;
                ESP_LOGI(TAG, "Codec open: %d Hz, %d ch", cur_hz, fs.channel);
            }
            size_t bytes = (size_t)samples * (size_t)(info.channels > 0 ? info.channels : 1) * sizeof(int16_t);
            esp_codec_dev_write(s_spk, pcm, bytes);
            total_samples += samples;
            s_pos_sec = (int)(total_samples / cur_hz);
        }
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
    s_spk = bsp_audio_codec_speaker_init();
    if (!s_spk) {
        ESP_LOGW(TAG, "bsp_audio_codec_speaker_init returned NULL");
        return ESP_FAIL;
    }
    esp_codec_dev_set_out_vol(s_spk, s_volume);
    ESP_LOGI(TAG, "Local ES8311 speaker ready");
    return ESP_OK;
}

esp_err_t local_player_play(const char *url) {
    local_player_stop();
    if (!url || !url[0]) return ESP_ERR_INVALID_ARG;
    strncpy(s_play_url, url, sizeof(s_play_url) - 1);
    s_play_url[sizeof(s_play_url) - 1] = '\0';
    s_stop_req = false;
    s_paused = false;
    BaseType_t ok = xTaskCreatePinnedToCore(player_task, "mp3_play", 10240, NULL, 5, &s_task, 1);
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
