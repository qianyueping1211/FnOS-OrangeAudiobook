#include "voice_search.h"
#include "local_player.h"
#include "secrets.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_http_client.h"
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "bsp/esp-bsp.h"
#include "esp_codec_dev.h"
#include "cJSON.h"

static const char *TAG = "voice_srch";

#define VOICE_SAMPLE_RATE  16000
#define VOICE_MAX_SECONDS  6
#define VOICE_MAX_BYTES    (VOICE_SAMPLE_RATE * 2 * VOICE_MAX_SECONDS)

static esp_codec_dev_handle_t s_mic = NULL;
static TaskHandle_t s_rec_task = NULL;
static uint8_t *s_pcm_buf = NULL;
static volatile size_t s_pcm_len = 0;
static volatile bool s_recording = false;
static volatile int s_live_level = 0;
static volatile int s_peak_l = 0;
static volatile int s_peak_r = 0;

static void rec_task(void *arg) {
    // Waveshare ESP32-S3-Touch-AMOLED-1.75: I2S1 TX (ES8311) is master clock, RX (ES7210) is slave!
    // Must open TX at 16kHz 2ch (muted) alongside ES7210, matching Waveshare 05_Spec_Analyzer.
    local_player_mic_clock_acquire(true);

    esp_codec_dev_sample_info_t fs = {
        .bits_per_sample = 16,
        .channel = 2,
        .sample_rate = VOICE_SAMPLE_RATE,
    };
    esp_codec_dev_close(s_mic);
    esp_codec_dev_set_in_gain(s_mic, 36.0f);
    if (esp_codec_dev_open(s_mic, &fs) != ESP_OK) {
        ESP_LOGE(TAG, "Mic open failed");
        local_player_mic_clock_acquire(false);
        s_recording = false;
        s_rec_task = NULL;
        vTaskDelete(NULL);
        return;
    }
    esp_codec_dev_set_in_gain(s_mic, 36.0f);

    s_pcm_len = 0;
    s_live_level = 0;
    s_peak_l = 0;
    s_peak_r = 0;

    int16_t stereo[512]; // 256 stereo frames (1024 bytes -> 512 bytes mono)
    while (s_recording && s_pcm_len + 512 <= VOICE_MAX_BYTES) {
        if (esp_codec_dev_read(s_mic, stereo, sizeof(stereo)) == ESP_OK) {
            int16_t *dst = (int16_t *)(s_pcm_buf + s_pcm_len);
            int32_t sum_l = 0, sum_r = 0;
            for (int i = 0; i < 256; i++) {
                int16_t l = stereo[i * 2];
                int16_t r = stereo[i * 2 + 1];
                int al = l < 0 ? -l : l;
                int ar = r < 0 ? -r : r;
                sum_l += al;
                sum_r += ar;
                if (al > s_peak_l) s_peak_l = al;
                if (ar > s_peak_r) s_peak_r = ar;
                // Pick stronger channel if one is dead, else average
                int32_t m = (s_peak_l > s_peak_r * 4) ? l : ((s_peak_r > s_peak_l * 4) ? r : ((int32_t)l + r) / 2);
                dst[i] = (int16_t)m;
            }
            s_pcm_len += 512;
            int avg = (int)((sum_l > sum_r ? sum_l : sum_r) / 256);
            int lvl = avg / 450;
            if (lvl > 5) lvl = 5;
            s_live_level = lvl;
        } else {
            vTaskDelay(pdMS_TO_TICKS(10));
        }
    }

    esp_codec_dev_close(s_mic);
    local_player_mic_clock_acquire(false);
    s_recording = false;
    s_live_level = 0;
    s_rec_task = NULL;
    vTaskDelete(NULL);
}

esp_err_t voice_search_start(void) {
    if (s_recording) return ESP_OK;
    if (!s_mic) {
        s_mic = bsp_audio_codec_microphone_init();
        if (!s_mic) {
            ESP_LOGE(TAG, "bsp_audio_codec_microphone_init failed");
            return ESP_FAIL;
        }
    }
    if (!s_pcm_buf) {
        s_pcm_buf = heap_caps_malloc(VOICE_MAX_BYTES, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
        if (!s_pcm_buf) return ESP_ERR_NO_MEM;
    }
    s_recording = true;
    BaseType_t ok = xTaskCreatePinnedToCore(rec_task, "mic_rec", 4096, NULL, 5, &s_rec_task, 1);
    if (ok != pdPASS) {
        s_recording = false;
        return ESP_FAIL;
    }
    ESP_LOGI(TAG, "Recording started...");
    return ESP_OK;
}

typedef struct {
    char  *buf;
    size_t len;
    size_t cap;
} asr_buf_t;

static esp_err_t asr_http_cb(esp_http_client_event_t *evt) {
    asr_buf_t *ab = (asr_buf_t *)evt->user_data;
    if (!ab) return ESP_OK;
    if (evt->event_id == HTTP_EVENT_ON_DATA && evt->data_len > 0) {
        size_t copy = evt->data_len;
        if (ab->len + copy >= ab->cap) copy = ab->cap - ab->len - 1;
        if (copy > 0) {
            memcpy(ab->buf + ab->len, evt->data, copy);
            ab->len += copy;
            ab->buf[ab->len] = '\0';
        }
    }
    return ESP_OK;
}

esp_err_t voice_search_stop_and_recognize(voice_result_t *out) {
    if (!out) return ESP_ERR_INVALID_ARG;
    memset(out, 0, sizeof(*out));

    s_recording = false;
    for (int i = 0; i < 40 && s_rec_task != NULL; i++) {
        vTaskDelay(pdMS_TO_TICKS(25));
    }

    size_t bytes = s_pcm_len;
    ESP_LOGI(TAG, "Recording stopped: %d bytes (%.2fs) peakL=%d peakR=%d",
             (int)bytes, (float)bytes / (VOICE_SAMPLE_RATE * 2), s_peak_l, s_peak_r);
    if (bytes < VOICE_SAMPLE_RATE / 2 || !APP_ASR_URL[0]) {
        return ESP_ERR_INVALID_SIZE;
    }

    char resp[1024] = "";
    asr_buf_t ab = { .buf = resp, .len = 0, .cap = sizeof(resp) };

    esp_http_client_config_t cfg = {
        .url = APP_ASR_URL,
        .method = HTTP_METHOD_POST,
        .timeout_ms = 10000,
        .event_handler = asr_http_cb,
        .user_data = &ab,
    };
    esp_http_client_handle_t cli = esp_http_client_init(&cfg);
    if (!cli) return ESP_FAIL;

    esp_http_client_set_header(cli, "Content-Type", "application/octet-stream");
    esp_http_client_set_post_field(cli, (const char *)s_pcm_buf, (int)bytes);

    esp_err_t err = esp_http_client_perform(cli);
    int status = esp_http_client_get_status_code(cli);
    esp_http_client_cleanup(cli);

    if (err != ESP_OK || status != 200) {
        ESP_LOGW(TAG, "ASR HTTP failed: err=%d status=%d", err, status);
        return ESP_FAIL;
    }

    cJSON *root = cJSON_Parse(resp);
    if (!root) return ESP_FAIL;

    cJSON *v;
    if (cJSON_IsString(v = cJSON_GetObjectItemCaseSensitive(root, "text")))
        snprintf(out->text, sizeof(out->text), "%s", v->valuestring);
    if (cJSON_IsString(v = cJSON_GetObjectItemCaseSensitive(root, "action")))
        snprintf(out->action, sizeof(out->action), "%s", v->valuestring);
    else
        snprintf(out->action, sizeof(out->action), "search");
    if (cJSON_IsString(v = cJSON_GetObjectItemCaseSensitive(root, "author")))
        snprintf(out->author, sizeof(out->author), "%s", v->valuestring);
    if (cJSON_IsString(v = cJSON_GetObjectItemCaseSensitive(root, "keyword")))
        snprintf(out->keyword, sizeof(out->keyword), "%s", v->valuestring);
    if (cJSON_IsString(v = cJSON_GetObjectItemCaseSensitive(root, "search")))
        snprintf(out->search, sizeof(out->search), "%s", v->valuestring);

    cJSON_Delete(root);
    ESP_LOGI(TAG, "ASR: action='%s' text='%s' author='%s' search='%s'", out->action, out->text, out->author, out->search);
    return out->search[0] ? ESP_OK : ESP_ERR_NOT_FOUND;
}

bool voice_search_is_recording(void) { return s_recording; }
int  voice_search_get_level(void)    { return s_live_level; }
float voice_search_get_seconds(void) { return (float)s_pcm_len / (VOICE_SAMPLE_RATE * 2); }
