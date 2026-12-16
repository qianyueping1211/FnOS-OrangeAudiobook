#pragma once

#include <stdbool.h>
#include "esp_err.h"
#include "esp_codec_dev.h"

typedef void (*local_player_end_cb_t)(void);

esp_err_t local_player_init(local_player_end_cb_t on_end);
esp_err_t local_player_play(const char *url);
esp_err_t local_player_play_at(const char *url, int start_sec, int dur_sec);
void local_player_pause(void);
void local_player_resume(void);
void local_player_stop(void);
void local_player_set_volume(int vol_0_100);
bool local_player_is_playing(void);
bool local_player_is_active(void);
int  local_player_get_position_sec(void);
void local_player_mic_clock_acquire(bool enable);
esp_codec_dev_handle_t local_player_get_mic_handle(void);
esp_codec_dev_handle_t local_player_get_spk_handle(void);
