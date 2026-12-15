#pragma once

#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include "app_config.h"

typedef struct {
    void (*on_toggle_play)(void);
    void (*on_prev_chapter)(void);
    void (*on_next_chapter)(void);
    void (*on_seek_percent)(int pct);
    void (*on_select_book)(int book_idx, shelf_tab_t tab);
    void (*on_select_playlist)(int playlist_idx);
    void (*on_select_playlist_book)(int book_idx);
    void (*on_back_playlists)(void);
    void (*on_select_chapter)(int chapter_idx);
    void (*on_switch_shelf_tab)(shelf_tab_t tab);
    void (*on_toggle_output)(output_mode_t mode);
    void (*on_toggle_favorite)(void);
    void (*on_set_volume)(int vol_0_100);
    void (*on_set_sleep)(int minutes);
    void (*on_set_brightness)(int pct);
    void (*on_voice_start)(void);
    void (*on_voice_stop)(void);
} ui_callbacks_t;

void ui_round_init(const ui_callbacks_t *cbs, const uint8_t *font_data, size_t font_size);
void ui_round_update_status(const app_status_t *st);
void ui_round_set_cover_image(const uint8_t *img_data, size_t img_len);
void ui_round_update_books(const book_item_t *books, int count, shelf_tab_t active_tab);
void ui_round_update_playlists(const playlist_item_t *pls, int count);
void ui_round_update_playlist_books(const char *pl_title, const book_item_t *books, int count);
void ui_round_update_chapters(const char *book_title, const chapter_item_t *chapters, int count, int active_idx);
void ui_round_show_player(void);
void ui_round_show_shelf(void);
void ui_round_go_back(void);
void ui_round_set_voice_banner(const char *msg); // NULL or "" hides banner
void ui_round_set_voice_level(int level_0_100);  // Live mic waveform bars (0..100)
void ui_round_update_battery(int pct, bool charging); // AXP2101 battery level (0..100, -1=unknown)
void ui_round_notify_activity(void);             // Wake AMOLED from auto-dim on button press
