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
    // Waveshare official TDM 4-slot mic capture:
    // Slot 0 = MIC1 (front), Slot 1 = MIC3 (ref), Slot 2 = MIC2 (front), Slot 3 = MIC4 (NC)
    local_player_mic_clock_acquire(true);

    esp_codec_dev_sample_info_t fs = {
        .bits_per_sample = 16,
        .channel = 4,
        .channel_mask = 0x0F,
        .sample_rate = VOICE_SAMPLE_RATE,
    };
    esp_codec_dev_close(s_mic);
    if (esp_codec_dev_open(s_mic, &fs) != ESP_OK) {
        ESP_LOGE(TAG, "Mic TDM open failed");
        local_player_mic_clock_acquire(false);
        s_recording = false;
        s_rec_task = NULL;
        vTaskDelete(NULL);
        return;
    }
    esp_codec_dev_set_in_channel_gain(s_mic, 0x05, 30.0f); // MIC1 (bit0) + MIC2 (bit2)

    s_pcm_len = 0;
    s_live_level = 0;
    s_peak_l = 0;
    s_peak_r = 0;

    int16_t tdm[1024]; // 256 frames x 4 TDM slots (2048 bytes -> 512 bytes mono)
    while (s_recording && s_pcm_len + 512 <= VOICE_MAX_BYTES) {
        if (esp_codec_dev_read(s_mic, tdm, sizeof(tdm)) == ESP_OK) {
            int16_t *dst = (int16_t *)(s_pcm_buf + s_pcm_len);
            int32_t sum_l = 0, sum_r = 0;
            for (int i = 0; i < 256; i++) {
                int16_t l = tdm[i * 4 + 0]; // MIC1
                int16_t r = tdm[i * 4 + 2]; // MIC2
                int al = l < 0 ? -l : l;
                int ar = r < 0 ? -r : r;
                sum_l += al;
                sum_r += ar;
                if (al > s_peak_l) s_peak_l = al;
                if (ar > s_peak_r) s_peak_r = ar;
                dst[i] = (int16_t)(((int32_t)l + r) / 2);
            }
            s_pcm_len += 512;
            int avg = (int)((sum_l > sum_r ? sum_l : sum_r) / 256);
            int lvl = avg / 400;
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
        s_mic = local_player_get_mic_handle();
        if (!s_mic) {
            ESP_LOGE(TAG, "local_player_get_mic_handle NULL");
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

void voice_search_boot_diag(void) {
    if (!s_mic) s_mic = local_player_get_mic_handle();
    if (!s_mic) {
        ESP_LOGE(TAG, "DIAG: mic handle NULL!");
        return;
    }
    local_player_mic_clock_acquire(true);
    esp_codec_dev_sample_info_t fs = {
        .bits_per_sample = 16,
        .channel = 4,
        .channel_mask = 0x0F,
        .sample_rate = VOICE_SAMPLE_RATE,
    };
    int r_open = esp_codec_dev_open(s_mic, &fs);
    int r_gain = esp_codec_dev_set_in_channel_gain(s_mic, 0x05, 30.0f);
    // Play a short 0.2s soft 500Hz test tone on ES8311 while reading ES7210 (tests both speaker & MIC3 loopback!)
    esp_codec_dev_handle_t spk = local_player_get_spk_handle();
    if (spk) {
        esp_codec_dev_set_out_mute(spk, false);
        esp_codec_dev_set_out_vol(spk, 70);
        int16_t tone[512]; // 256 stereo frames = 16ms at 16kHz (500Hz = 32 samples/cycle)
        for (int i = 0; i < 256; i++) {
            int16_t v = ((i % 32) < 16) ? 3000 : -3000;
            tone[i * 2] = v;
            tone[i * 2 + 1] = v;
        }
        for (int k = 0; k < 12; k++) {
            esp_codec_dev_write(spk, tone, sizeof(tone));
        }
        esp_codec_dev_set_out_mute(spk, true);
    }
    int16_t buf[1024] = {0};
    int peak[4] = {0, 0, 0, 0};
    int r_read = 0;
    for (int k = 0; k < 12; k++) {
        r_read = esp_codec_dev_read(s_mic, buf, sizeof(buf));
        for (int i = 0; i < 256; i++) {
            for (int c = 0; c < 4; c++) {
                int a = buf[i * 4 + c] < 0 ? -buf[i * 4 + c] : buf[i * 4 + c];
                if (a > peak[c]) peak[c] = a;
            }
        }
    }
    int reg00 = -1, reg01 = -1, reg02 = -1, reg11 = -1, reg12 = -1;
    esp_codec_dev_read_reg(s_mic, 0x00, &reg00);
    esp_codec_dev_read_reg(s_mic, 0x01, &reg01);
    esp_codec_dev_read_reg(s_mic, 0x02, &reg02);
    esp_codec_dev_read_reg(s_mic, 0x11, &reg11);
    esp_codec_dev_read_reg(s_mic, 0x12, &reg12);
    ESP_LOGI(TAG, "DIAG-TDM: open=%d gain=%d read=%d peak=[%d,%d,%d,%d] raw=[%d,%d,%d,%d] reg[00=%02x 01=%02x 02=%02x 11=%02x 12=%02x]",
             r_open, r_gain, r_read, peak[0], peak[1], peak[2], peak[3], buf[0], buf[1], buf[2], buf[3],
             reg00, reg01, reg02, reg11, reg12);

    // Probe AXP2101 (0x34) LDO enable reg 0x90 & TCA9554 (0x20) regs 0x00..0x03
    i2c_master_bus_handle_t bus = bsp_i2c_get_handle();
    if (bus) {
        i2c_device_config_t dc = { .dev_addr_length = I2C_ADDR_BIT_LEN_7, .device_address = 0x34, .scl_speed_hz = 400000 };
        i2c_master_dev_handle_t dev = NULL;
        if (i2c_master_bus_add_device(bus, &dc, &dev) == ESP_OK) {
            uint8_t r = 0x90, v90 = 0xFF, r91 = 0x91, v91 = 0xFF;
            i2c_master_transmit_receive(dev, &r, 1, &v90, 1, 100);
            i2c_master_transmit_receive(dev, &r91, 1, &v91, 1, 100);
            ESP_LOGI(TAG, "DIAG-AXP2101: reg90=0x%02x reg91=0x%02x", v90, v91);
            i2c_master_bus_rm_device(dev);
        }
        dc.device_address = 0x20;
        if (i2c_master_bus_add_device(bus, &dc, &dev) == ESP_OK) {
            uint8_t r0 = 0, v[4] = {0};
            i2c_master_transmit_receive(dev, &r0, 1, v, 4, 100);
            ESP_LOGI(TAG, "DIAG-TCA9554: in=0x%02x out=0x%02x pol=0x%02x cfg=0x%02x", v[0], v[1], v[2], v[3]);
            i2c_master_bus_rm_device(dev);
        }
    }
    esp_codec_dev_close(s_mic);
    local_player_mic_clock_acquire(false);
}
