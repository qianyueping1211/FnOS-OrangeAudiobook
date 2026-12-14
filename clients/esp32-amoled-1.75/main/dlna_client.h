#pragma once

#include <stdbool.h>
#include <stddef.h>
#include "esp_err.h"

void dlna_init(void);
bool dlna_discover(int timeout_ms);
bool dlna_is_available(void);
const char *dlna_get_device_name(void);

esp_err_t dlna_play_url(const char *audio_url, const char *title);
esp_err_t dlna_pause(void);
esp_err_t dlna_resume(void);
esp_err_t dlna_stop(void);
esp_err_t dlna_seek(int seconds);
esp_err_t dlna_set_volume(int vol_0_100);
esp_err_t dlna_get_position(int *pos_sec, int *dur_sec);
esp_err_t dlna_get_transport_state(bool *is_playing, bool *is_stopped);
