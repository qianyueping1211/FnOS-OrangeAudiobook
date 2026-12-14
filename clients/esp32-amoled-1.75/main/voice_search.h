#pragma once

#include <stdbool.h>
#include <stddef.h>
#include "esp_err.h"

typedef struct {
    char text[128];
    char action[16]; // "play" or "search"
    char author[64];
    char keyword[96];
    char search[96];
} voice_result_t;

// Start recording 16kHz 16-bit mono PCM into PSRAM (max 6 seconds)
esp_err_t voice_search_start(void);

// Stop recording and POST PCM to local FnOS SenseVoice ASR server
esp_err_t voice_search_stop_and_recognize(voice_result_t *out);

bool voice_search_is_recording(void);
int  voice_search_get_level(void);   // 0..5 live mic energy bars
float voice_search_get_seconds(void);
void voice_search_boot_diag(void);
