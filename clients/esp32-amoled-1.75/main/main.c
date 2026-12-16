#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "freertos/queue.h"
#include "nvs_flash.h"
#include "esp_spiffs.h"
#include "esp_heap_caps.h"
#include "esp_timer.h"
#include "esp_log.h"
#include "driver/gpio.h"
#include "driver/i2c_master.h"
#include "bsp/esp-bsp.h"
#include "bsp/display.h"
#include "esp_lv_adapter.h"

extern esp_err_t bsp_touch_new(const bsp_display_cfg_t *cfg, esp_lcd_touch_handle_t *ret_touch);

#include "secrets.h"
#include "app_config.h"
#include "wifi_manager.h"
#include "orange_api.h"
#include "dlna_client.h"
#include "local_player.h"
#include "voice_search.h"
#include "ui_round.h"

static const char *TAG = "orange_app";

typedef enum {
    CMD_TOGGLE_PLAY = 1,
    CMD_PREV_CHAPTER,
    CMD_NEXT_CHAPTER,
    CMD_SEEK_PCT,
    CMD_SELECT_BOOK,
    CMD_SELECT_PLAYLIST,
    CMD_SELECT_PLAYLIST_BOOK,
    CMD_BACK_PLAYLISTS,
    CMD_SELECT_CHAPTER,
    CMD_SWITCH_TAB,
    CMD_SET_OUTPUT,
    CMD_TOGGLE_FAVORITE,
    CMD_SET_VOLUME,
    CMD_SET_SLEEP,
    CMD_SET_BRIGHTNESS,
    CMD_TRACK_ENDED,
    CMD_VOICE_START,
    CMD_VOICE_STOP,
    CMD_GO_BACK,
} app_cmd_type_t;

typedef struct {
    app_cmd_type_t type;
    int arg1;
    int arg2;
} app_cmd_t;

static QueueHandle_t s_cmd_q = NULL;

static app_status_t    s_state = {0};
static book_item_t    *s_books = NULL;
static int             s_book_count = 0;
static book_item_t    *s_fav_books = NULL;
static int             s_fav_count = 0;
static book_item_t    *s_search_books = NULL;
static int             s_search_count = 0;
static shelf_tab_t     s_shelf_tab = SHELF_RECENT;
static playlist_item_t *s_playlists = NULL;
static int             s_playlist_count = 0;
static book_item_t    *s_pl_books = NULL;
static int             s_pl_book_count = 0;
static chapter_item_t *s_chapters = NULL;
static int             s_chapter_count = 0;

static void post_cmd(app_cmd_type_t t, int a1, int a2) {
    if (!s_cmd_q) return;
    app_cmd_t cmd = { .type = t, .arg1 = a1, .arg2 = a2 };
    xQueueSend(s_cmd_q, &cmd, 0);
}

static void post_cmd_urgent(app_cmd_type_t t, int a1, int a2) {
    if (!s_cmd_q) return;
    app_cmd_t cmd = { .type = t, .arg1 = a1, .arg2 = a2 };
    xQueueSendToFront(s_cmd_q, &cmd, 0);
}

// UI -> Controller callbacks
static void cb_toggle_play(void) { post_cmd_urgent(CMD_TOGGLE_PLAY, 0, 0); }
static void cb_prev_chap(void)   { post_cmd(CMD_PREV_CHAPTER, 0, 0); }
static void cb_next_chap(void)   { post_cmd(CMD_NEXT_CHAPTER, 0, 0); }
static void cb_seek_pct(int p)   { post_cmd(CMD_SEEK_PCT, p, 0); }
static void cb_sel_book(int idx, shelf_tab_t tab) { post_cmd(CMD_SELECT_BOOK, idx, (int)tab); }
static void cb_sel_pl(int idx)   { post_cmd(CMD_SELECT_PLAYLIST, idx, 0); }
static void cb_sel_pl_book(int idx) { post_cmd(CMD_SELECT_PLAYLIST_BOOK, idx, 0); }
static void cb_back_pls(void)    { post_cmd(CMD_BACK_PLAYLISTS, 0, 0); }
static void cb_sel_chap(int idx) { post_cmd(CMD_SELECT_CHAPTER, idx, 0); }
static void cb_tab(shelf_tab_t tab) { post_cmd(CMD_SWITCH_TAB, (int)tab, 0); }
static void cb_output(output_mode_t m) { post_cmd(CMD_SET_OUTPUT, (int)m, 0); }
static void cb_toggle_fav(void)  { post_cmd(CMD_TOGGLE_FAVORITE, 0, 0); }
static void cb_vol(int v)        { post_cmd_urgent(CMD_SET_VOLUME, v, 0); }
static void cb_sleep(int m)      { post_cmd(CMD_SET_SLEEP, m, 0); }
static void cb_bright(int b)     {
    bsp_display_brightness_set(b);
    post_cmd_urgent(CMD_SET_BRIGHTNESS, b, 0);
}
static void cb_local_ended(void) { post_cmd(CMD_TRACK_ENDED, 0, 0); }
static void cb_voice_start(void) { post_cmd_urgent(CMD_VOICE_START, 0, 0); }
static void cb_voice_stop(void)  { post_cmd_urgent(CMD_VOICE_STOP, 0, 0); }

extern const uint8_t _binary_font_ttf_start[];
extern const uint8_t _binary_font_ttf_end[];

static const uint8_t *get_embedded_font(size_t *out_size) {
    *out_size = (size_t)(_binary_font_ttf_end - _binary_font_ttf_start);
    ESP_LOGI(TAG, "Embedded Chinese font ready (%d bytes)", (int)*out_size);
    return _binary_font_ttf_start;
}

static void save_settings_nvs(void) {
    nvs_handle_t h;
    if (nvs_open("orange_cfg", NVS_READWRITE, &h) == ESP_OK) {
        nvs_set_i32(h, "vol", s_state.volume);
        nvs_set_i32(h, "brt", s_state.brightness);
        nvs_set_i32(h, "out", (int32_t)s_state.output_mode);
        nvs_commit(h);
        nvs_close(h);
    }
}

static void load_settings_nvs(void) {
    s_state.output_mode = OUTPUT_LOCAL;
    s_state.volume = 85;
    s_state.brightness = 85;
    nvs_handle_t h;
    if (nvs_open("orange_cfg", NVS_READONLY, &h) == ESP_OK) {
        int32_t v = 0;
        if (nvs_get_i32(h, "vol", &v) == ESP_OK && v >= 0 && v <= 100) s_state.volume = (int)v;
        if (nvs_get_i32(h, "brt", &v) == ESP_OK && v >= 10 && v <= 100) s_state.brightness = (int)v;
        if (nvs_get_i32(h, "out", &v) == ESP_OK && (v == OUTPUT_DLNA || v == OUTPUT_LOCAL)) {
            s_state.output_mode = (output_mode_t)v;
        }
        nvs_close(h);
    }
}

static void stop_current_playback(void) {
    if (s_state.output_mode == OUTPUT_DLNA) {
        dlna_stop();
    } else {
        local_player_stop();
    }
    s_state.is_playing = false;
}

static void play_chapter_index(int idx, int start_pos_sec) {
    if (idx < 0 || idx >= s_chapter_count) return;
    s_state.current_chapter_idx = idx;
    chapter_item_t *ch = &s_chapters[idx];

    snprintf(s_state.current_book.last_chapter_id, sizeof(s_state.current_book.last_chapter_id), "%s", ch->id);
    snprintf(s_state.current_book.last_chapter_title, sizeof(s_state.current_book.last_chapter_title), "%s", ch->title);
    s_state.pos_sec = start_pos_sec;
    s_state.dur_sec = ch->duration;
    snprintf(s_state.status_text, sizeof(s_state.status_text), "缓冲中: %.160s", ch->title);
    ui_round_update_status(&s_state);
    ui_round_update_chapters(s_state.current_book.title, s_chapters, s_chapter_count, idx);

    stop_current_playback();
    orange_api_prepare_chapter(ch->id);

    char stream_url[MAX_URL_LEN];
    orange_api_build_stream_url(ch->id, stream_url, sizeof(stream_url));

    esp_err_t err = ESP_FAIL;
    if (s_state.output_mode == OUTPUT_DLNA && dlna_is_available()) {
        err = dlna_play_url(stream_url, ch->title);
        if (err == ESP_OK && start_pos_sec > 3) {
            vTaskDelay(pdMS_TO_TICKS(800));
            dlna_seek(start_pos_sec);
        }
    } else {
        s_state.output_mode = OUTPUT_LOCAL;
        err = local_player_play_at(stream_url, start_pos_sec, ch->duration);
    }

    if (err == ESP_OK) {
        s_state.is_playing = true;
        snprintf(s_state.status_text, sizeof(s_state.status_text), "%s", ch->title);
    } else {
        s_state.is_playing = false;
        snprintf(s_state.status_text, sizeof(s_state.status_text), "播放失败，点重试");
    }
    ui_round_update_status(&s_state);
}

static bool is_book_in_favorites(const char *book_id) {
    if (!book_id || !book_id[0] || !s_fav_books) return false;
    for (int i = 0; i < s_fav_count; i++) {
        if (strcmp(s_fav_books[i].id, book_id) == 0) return true;
    }
    return false;
}

static void load_book_and_optionally_play(const book_item_t *book, bool auto_play) {
    if (!book) return;
    s_state.current_book = *book;
    s_state.has_current_book = true;
    s_state.is_favorite = is_book_in_favorites(book->id);
    s_state.pos_sec = book->last_position;
    s_state.dur_sec = book->last_duration;
    snprintf(s_state.status_text, sizeof(s_state.status_text), "%s",
             book->last_chapter_title[0] ? book->last_chapter_title : "加载章节...");
    ui_round_update_status(&s_state);

    s_chapter_count = orange_api_get_chapters(book->id, s_chapters, MAX_CHAPTERS);
    int target_idx = 0;
    if (book->last_chapter_id[0]) {
        for (int i = 0; i < s_chapter_count; i++) {
            if (strcmp(s_chapters[i].id, book->last_chapter_id) == 0) {
                target_idx = i;
                break;
            }
        }
    }
    s_state.current_chapter_idx = target_idx;
    if (s_chapter_count > 0) {
        snprintf(s_state.status_text, sizeof(s_state.status_text), "%s", s_chapters[target_idx].title);
        s_state.pos_sec = book->last_position;
        s_state.dur_sec = s_chapters[target_idx].duration > 0 ? s_chapters[target_idx].duration : book->last_duration;
        ui_round_update_chapters(book->title, s_chapters, s_chapter_count, target_idx);
    } else {
        snprintf(s_state.status_text, sizeof(s_state.status_text), "暂无章节");
    }
    ui_round_update_status(&s_state);

    if (auto_play && s_chapter_count > 0) {
        play_chapter_index(target_idx, book->last_position);
    }
}

static void load_shelf(shelf_tab_t tab) {
    s_shelf_tab = tab;
    if (tab == SHELF_RECENT) {
        s_book_count = orange_api_get_recent(s_books, MAX_BOOKS);
        ui_round_update_books(s_books, s_book_count, tab);
    } else if (tab == SHELF_ALL) {
        // Search tab: only populated after voice search (no full-library dump)
        ui_round_update_books(s_search_books, s_search_count, tab);
    } else {
        s_book_count = orange_api_get_favorites(s_books, MAX_BOOKS);
        ui_round_update_books(s_books, s_book_count, tab);
    }
}

static void dlna_bg_task(void *arg) {
    (void)arg;
    dlna_init();
    dlna_discover(2500);
    s_state.dlna_available = dlna_is_available();
    snprintf(s_state.dlna_name, sizeof(s_state.dlna_name), "%s", dlna_get_device_name());
    if (s_state.output_mode == OUTPUT_DLNA && !s_state.dlna_available) {
        s_state.output_mode = OUTPUT_LOCAL;
    }
    ui_round_update_status(&s_state);
    vTaskDelete(NULL);
}

static void app_worker_task(void *arg) {
    // 1. Wait for Wi-Fi (already started in parallel inside app_main before LCD init!)
    if (!wifi_manager_is_connected()) {
        snprintf(s_state.status_text, sizeof(s_state.status_text), "正在连接 %s...", APP_WIFI_SSID);
        ui_round_update_status(&s_state);
        while (!wifi_manager_wait_connected(10000)) {
            snprintf(s_state.status_text, sizeof(s_state.status_text), "Wi-Fi 重连中...");
            ui_round_update_status(&s_state);
        }
    }
    s_state.wifi_connected = true;
    wifi_manager_get_ip(s_state.ip_addr, sizeof(s_state.ip_addr));

    // 2. Discover DLNA speaker asynchronously in background (saves 2.5s on every boot!)
    xTaskCreatePinnedToCore(dlna_bg_task, "dlna_bg", 4096, NULL, 2, NULL, 0);

    // 3. Auto-login OrangeAudiobook immediately (persistent Keep-Alive TCP!)
    snprintf(s_state.status_text, sizeof(s_state.status_text), "自动登录橙子听书...");
    ui_round_update_status(&s_state);
    while (orange_api_login() != ESP_OK) {
        snprintf(s_state.status_text, sizeof(s_state.status_text), "登录重试中...");
        ui_round_update_status(&s_state);
        vTaskDelay(pdMS_TO_TICKS(2000));
    }
    s_state.logged_in = true;

    // 4. Prioritize Recent + First Book so player is ready in <2s, then load Favorites & Playlists
    load_shelf(SHELF_RECENT);
    if (s_book_count > 0) {
        load_book_and_optionally_play(&s_books[0], false);
    }
    s_fav_count = orange_api_get_favorites(s_fav_books, MAX_BOOKS);
    if (s_state.has_current_book) {
        s_state.is_favorite = is_book_in_favorites(s_state.current_book.id);
        ui_round_update_status(&s_state);
    } else if (s_fav_count > 0) {
        memcpy(s_books, s_fav_books, sizeof(book_item_t) * s_fav_count);
        s_book_count = s_fav_count;
        load_book_and_optionally_play(&s_books[0], false);
    }
    s_playlist_count = orange_api_get_playlists(s_playlists, MAX_PLAYLISTS);
    ui_round_update_playlists(s_playlists, s_playlist_count);

    // 5. Main command + periodic poll loop
    int64_t last_poll_ms = 0;
    int64_t last_sync_ms = 0;

    while (1) {
        app_cmd_t cmd;
        if (xQueueReceive(s_cmd_q, &cmd, pdMS_TO_TICKS(voice_search_is_recording() ? 60 : 250)) == pdTRUE) {
            switch (cmd.type) {
                case CMD_TOGGLE_PLAY:
                    if (!s_state.has_current_book || s_chapter_count == 0) break;
                    if (s_state.is_playing) {
                        if (s_state.output_mode == OUTPUT_DLNA) {
                            if (dlna_pause() != ESP_OK) dlna_stop();
                        } else {
                            local_player_pause();
                        }
                        s_state.is_playing = false;
                        ui_round_update_status(&s_state);
                    } else {
                        if (s_state.output_mode == OUTPUT_DLNA) {
                            if (dlna_resume() != ESP_OK) {
                                play_chapter_index(s_state.current_chapter_idx, s_state.pos_sec);
                            } else {
                                s_state.is_playing = true;
                                ui_round_update_status(&s_state);
                            }
                        } else {
                            if (local_player_is_active()) {
                                local_player_resume();
                                s_state.is_playing = true;
                                ui_round_update_status(&s_state);
                            } else {
                                play_chapter_index(s_state.current_chapter_idx, s_state.pos_sec);
                            }
                        }
                    }
                    break;

                case CMD_PREV_CHAPTER:
                    if (s_state.current_chapter_idx > 0) {
                        play_chapter_index(s_state.current_chapter_idx - 1, 0);
                    }
                    break;

                case CMD_NEXT_CHAPTER:
                    if (s_state.current_chapter_idx + 1 < s_chapter_count) {
                        play_chapter_index(s_state.current_chapter_idx + 1, 0);
                    }
                    break;

                case CMD_SEEK_PCT:
                    if (s_state.dur_sec > 0) {
                        int target = s_state.dur_sec * cmd.arg1 / 100;
                        s_state.pos_sec = target;
                        if (s_state.output_mode == OUTPUT_DLNA) {
                            dlna_seek(target);
                            ui_round_update_status(&s_state);
                        } else if (s_state.is_playing && s_chapter_count > 0) {
                            play_chapter_index(s_state.current_chapter_idx, target);
                        } else {
                            ui_round_update_status(&s_state);
                        }
                    }
                    break;

                case CMD_SELECT_BOOK:
                    if ((shelf_tab_t)cmd.arg2 == SHELF_ALL) {
                        if (cmd.arg1 >= 0 && cmd.arg1 < s_search_count) {
                            load_book_and_optionally_play(&s_search_books[cmd.arg1], true);
                        }
                    } else if (cmd.arg1 >= 0 && cmd.arg1 < s_book_count) {
                        load_book_and_optionally_play(&s_books[cmd.arg1], true);
                    }
                    break;

                case CMD_SELECT_PLAYLIST:
                    if (cmd.arg1 >= 0 && cmd.arg1 < s_playlist_count) {
                        s_pl_book_count = orange_api_get_playlist_books(s_playlists[cmd.arg1].id, s_pl_books, MAX_BOOKS);
                        ui_round_update_playlist_books(s_playlists[cmd.arg1].title, s_pl_books, s_pl_book_count);
                    }
                    break;

                case CMD_SELECT_PLAYLIST_BOOK:
                    if (cmd.arg1 >= 0 && cmd.arg1 < s_pl_book_count) {
                        load_book_and_optionally_play(&s_pl_books[cmd.arg1], true);
                    }
                    break;

                case CMD_BACK_PLAYLISTS:
                    ui_round_update_playlists(s_playlists, s_playlist_count);
                    break;

                case CMD_SELECT_CHAPTER:
                    play_chapter_index(cmd.arg1, 0);
                    break;

                case CMD_SWITCH_TAB:
                    load_shelf((shelf_tab_t)cmd.arg1);
                    break;

                case CMD_SET_OUTPUT: {
                    output_mode_t next_mode = (output_mode_t)cmd.arg1;
                    if (next_mode != s_state.output_mode) {
                        bool was_playing = s_state.is_playing;
                        int saved_pos = s_state.pos_sec;
                        stop_current_playback();
                        s_state.output_mode = next_mode;
                        save_settings_nvs();
                        ui_round_update_status(&s_state);
                        if (was_playing && s_chapter_count > 0) {
                            play_chapter_index(s_state.current_chapter_idx, saved_pos);
                        }
                    }
                    break;
                }

                case CMD_TOGGLE_FAVORITE:
                    if (!s_state.has_current_book || !s_state.logged_in) break;
                    s_state.is_favorite = !s_state.is_favorite;
                    ui_round_update_status(&s_state);
                    if (orange_api_set_favorite(s_state.current_book.id, s_state.is_favorite) == ESP_OK) {
                        // Update local RAM favorites cache immediately (0 extra HTTP round-trip!)
                        if (s_state.is_favorite) {
                            if (!is_book_in_favorites(s_state.current_book.id) && s_fav_count < MAX_BOOKS) {
                                memmove(&s_fav_books[1], &s_fav_books[0], sizeof(book_item_t) * s_fav_count);
                                s_fav_books[0] = s_state.current_book;
                                s_fav_count++;
                            }
                        } else {
                            for (int i = 0; i < s_fav_count; i++) {
                                if (strcmp(s_fav_books[i].id, s_state.current_book.id) == 0) {
                                    if (i + 1 < s_fav_count) {
                                        memmove(&s_fav_books[i], &s_fav_books[i + 1],
                                                sizeof(book_item_t) * (s_fav_count - i - 1));
                                    }
                                    s_fav_count--;
                                    break;
                                }
                            }
                        }
                        if (s_shelf_tab == SHELF_FAVORITES) {
                            memcpy(s_books, s_fav_books, sizeof(book_item_t) * s_fav_count);
                            s_book_count = s_fav_count;
                            ui_round_update_books(s_books, s_book_count, SHELF_FAVORITES);
                        }
                    } else {
                        s_state.is_favorite = !s_state.is_favorite;
                        ui_round_update_status(&s_state);
                    }
                    break;

                case CMD_SET_VOLUME:
                    s_state.volume = cmd.arg1;
                    save_settings_nvs();
                    if (s_state.output_mode == OUTPUT_DLNA) dlna_set_volume(s_state.volume);
                    else local_player_set_volume(s_state.volume);
                    ui_round_update_status(&s_state);
                    break;

                case CMD_SET_BRIGHTNESS:
                    s_state.brightness = cmd.arg1;
                    save_settings_nvs();
                    bsp_display_brightness_set(s_state.brightness);
                    ui_round_update_status(&s_state);
                    break;

                case CMD_SET_SLEEP:
                    s_state.sleep_minutes = cmd.arg1;
                    if (cmd.arg1 > 0) {
                        s_state.sleep_deadline_ms = esp_timer_get_time() / 1000 + (int64_t)cmd.arg1 * 60000LL;
                    } else {
                        s_state.sleep_deadline_ms = 0;
                    }
                    ui_round_update_status(&s_state);
                    break;

                case CMD_TRACK_ENDED:
                    if (s_state.sleep_minutes == -1) {
                        s_state.sleep_minutes = 0;
                        s_state.is_playing = false;
                        ui_round_update_status(&s_state);
                    } else if (s_state.current_chapter_idx + 1 < s_chapter_count) {
                        play_chapter_index(s_state.current_chapter_idx + 1, 0);
                    } else {
                        s_state.is_playing = false;
                        ui_round_update_status(&s_state);
                    }
                    break;

                case CMD_VOICE_START:
                    ui_round_set_voice_banner("正在录音 0.0s");
                    if (s_state.output_mode == OUTPUT_LOCAL && s_state.is_playing) {
                        local_player_pause();
                    }
                    voice_search_start();
                    break;

                case CMD_VOICE_STOP: {
                    ui_round_set_voice_banner("识别中...");
                    voice_result_t vr;
                    bool started_new = false;
                    if (voice_search_stop_and_recognize(&vr) == ESP_OK) {
                        char rec_msg[160];
                        snprintf(rec_msg, sizeof(rec_msg), "识别: %.100s", vr.text[0] ? vr.text : vr.search);
                        ui_round_set_voice_banner(rec_msg);
                        int n = orange_api_search_books(vr.search, s_search_books, MAX_BOOKS);
                        if (n == 0 && vr.author[0] && strcmp(vr.author, vr.search) != 0) {
                            n = orange_api_search_books(vr.author, s_search_books, MAX_BOOKS);
                        }
                        s_search_count = n;
                        ui_round_update_books(s_search_books, s_search_count, SHELF_ALL);
                        vTaskDelay(pdMS_TO_TICKS(300));
                        ui_round_set_voice_banner(NULL);
                        if (n > 0) {
                            if (strcmp(vr.action, "play") == 0) {
                                ui_round_show_player();
                                load_book_and_optionally_play(&s_search_books[0], true);
                                started_new = true;
                            } else {
                                ui_round_show_shelf();
                            }
                        } else {
                            ui_round_show_shelf();
                            snprintf(s_state.status_text, sizeof(s_state.status_text), "未找到: %.100s", vr.search);
                            ui_round_update_status(&s_state);
                        }
                    } else {
                        ui_round_set_voice_banner("未听清，请重试");
                        vTaskDelay(pdMS_TO_TICKS(900));
                        ui_round_set_voice_banner(NULL);
                        if (!s_state.has_current_book) {
                            snprintf(s_state.status_text, sizeof(s_state.status_text), "未听清，请重试");
                            ui_round_update_status(&s_state);
                        }
                    }
                    // If voice search didn't start a new book, resume local playback & reopen ES8311 cleanly
                    if (!started_new && s_state.output_mode == OUTPUT_LOCAL && s_state.is_playing && local_player_is_active()) {
                        local_player_resume();
                    }
                    break;
                }

                case CMD_GO_BACK:
                    ui_round_go_back();
                    break;
            }
        }

        int64_t now_ms = esp_timer_get_time() / 1000;

        // Live recording timer + animated 5-bar waveform while side button is held
        if (voice_search_is_recording()) {
            int lvl = voice_search_get_level();
            ui_round_set_voice_level(lvl);
            char vmsg[48];
            snprintf(vmsg, sizeof(vmsg), "正在聆听  %.1fs", voice_search_get_seconds());
            ui_round_set_voice_banner(vmsg);
        }

        // Sleep timer check
        if (s_state.sleep_minutes > 0 && s_state.sleep_deadline_ms > 0 && now_ms >= s_state.sleep_deadline_ms) {
            stop_current_playback();
            s_state.sleep_minutes = 0;
            s_state.sleep_deadline_ms = 0;
            ui_round_update_status(&s_state);
        }

        // Smooth local 1s tick + detect failed local stream (e.g. HTTP 500 VIP chapter)
        static int64_t last_tick_ms = 0;
        if (s_state.is_playing && now_ms - last_tick_ms >= 1000) {
            last_tick_ms = now_ms;
            if (s_state.output_mode == OUTPUT_LOCAL && !local_player_is_active()) {
                s_state.is_playing = false;
                if (s_state.pos_sec == 0) {
                    snprintf(s_state.status_text, sizeof(s_state.status_text), "无法播放，请换一集");
                }
            } else {
                s_state.pos_sec++;
            }
            ui_round_update_status(&s_state);
        }

        if (s_state.is_playing && now_ms - last_poll_ms >= 5000) {
            last_poll_ms = now_ms;
            if (s_state.output_mode == OUTPUT_DLNA) {
                int p = 0, d = 0;
                if (dlna_get_position(&p, &d) == ESP_OK) {
                    if (p > 0) s_state.pos_sec = p;
                    if (d > 0) s_state.dur_sec = d;
                }
                if (s_state.dur_sec > 10 && s_state.pos_sec >= s_state.dur_sec - 8) {
                    bool playing = true, stopped = false;
                    if (dlna_get_transport_state(&playing, &stopped) == ESP_OK && stopped) {
                        post_cmd(CMD_TRACK_ENDED, 0, 0);
                    }
                }
            } else {
                int lp = local_player_get_position_sec();
                if (lp > 0) s_state.pos_sec = lp;
            }
            ui_round_update_status(&s_state);
        }

        // Sync progress back to server every 12s
        if (s_state.is_playing && s_state.has_current_book && now_ms - last_sync_ms >= 12000) {
            last_sync_ms = now_ms;
            if (s_state.current_chapter_idx < s_chapter_count) {
                orange_api_report_progress(
                    s_state.current_book.id,
                    s_chapters[s_state.current_chapter_idx].id,
                    s_state.pos_sec,
                    s_state.dur_sec
                );
            }
        }
    }
}

static void co5300_rounder_cb(lv_event_t *e) {
    lv_area_t *area = lv_event_get_invalidated_area(e);
    if (!area) return;
    area->x1 = area->x1 & ~1;
    area->y1 = area->y1 & ~1;
    area->x2 = area->x2 | 1;
    area->y2 = area->y2 | 1;
}

static void start_display_low_dma(void) {
    bsp_display_cfg_t cfg = {
        .lv_adapter_cfg = ESP_LV_ADAPTER_DEFAULT_CONFIG(),
        .rotation = ESP_LV_ADAPTER_ROTATE_0,
        .tear_avoid_mode = ESP_LV_ADAPTER_TEAR_AVOID_MODE_NONE,
        .touch_flags = { .swap_xy = 0, .mirror_x = 1, .mirror_y = 1 },
    };
    ESP_ERROR_CHECK(esp_lv_adapter_init(&cfg.lv_adapter_cfg));

    esp_lcd_panel_handle_t panel = NULL;
    esp_lcd_panel_io_handle_t io = NULL;
    const bsp_display_config_t disp_new_cfg = {
        .max_transfer_sz = BSP_LCD_H_RES * 36 * BSP_LCD_BITS_PER_PIXEL / 8,
    };
    ESP_ERROR_CHECK(bsp_display_new(&disp_new_cfg, &panel, &io));

    esp_lv_adapter_display_config_t disp_cfg = {
        .panel = panel,
        .panel_io = io,
        .profile = {
            .interface = ESP_LV_ADAPTER_PANEL_IF_OTHER,
            .rotation = cfg.rotation,
            .hor_res = BSP_LCD_H_RES,
            .ver_res = BSP_LCD_V_RES,
            .buffer_height = 24,
            .use_psram = false,
            .enable_ppa_accel = false,
            .require_double_buffer = false,
        },
        .tear_avoid_mode = cfg.tear_avoid_mode,
    };
    lv_display_t *disp = esp_lv_adapter_register_display(&disp_cfg);
    assert(disp);
    lv_display_add_event_cb(disp, co5300_rounder_cb, LV_EVENT_INVALIDATE_AREA, NULL);

    esp_lcd_touch_handle_t tp = NULL;
    ESP_ERROR_CHECK(bsp_touch_new(&cfg, &tp));
    const esp_lv_adapter_touch_config_t touch_cfg = ESP_LV_ADAPTER_TOUCH_DEFAULT_CONFIG(disp, tp);
    esp_lv_adapter_register_touch(&touch_cfg);

    bsp_display_brightness_init();
    ESP_ERROR_CHECK(esp_lv_adapter_start());
}

static void side_button_task(void *arg) {
    // 1. Physical side BOOT button (GPIO 0, active-low): Short Click = Play/Pause, Hold (>=350ms) = Voice Search
    gpio_config_t io_conf = {
        .pin_bit_mask = (1ULL << GPIO_NUM_0),
        .mode = GPIO_MODE_INPUT,
        .pull_up_en = GPIO_PULLUP_ENABLE,
        .pull_down_en = GPIO_PULLDOWN_DISABLE,
        .intr_type = GPIO_INTR_DISABLE,
    };
    gpio_config(&io_conf);

    // 2. Physical PWR button via AXP2101 (0x34) INTSTS2 bit3 (PKEY_SHORT = 0x08): Short Click = Go Back
    i2c_master_dev_handle_t axp = NULL;
    i2c_master_bus_handle_t bus = bsp_i2c_get_handle();
    if (bus) {
        i2c_device_config_t dc = {
            .dev_addr_length = I2C_ADDR_BIT_LEN_7,
            .device_address = 0x34,
            .scl_speed_hz = 100000,
        };
        if (i2c_master_bus_add_device(bus, &dc, &axp) == ESP_OK && axp) {
            uint8_t en[2]  = { 0x41, 0x08 }; // INTEN2: enable PKEY_SHORT
            uint8_t clr[2] = { 0x49, 0xFF }; // INTSTS2: clear pending
            i2c_master_transmit(axp, en, 2, 50);
            i2c_master_transmit(axp, clr, 2, 50);
            // Ensure AXP2101 charger (bit1=0x02) & fuel gauge (bit3=0x08) are enabled
            uint8_t r18 = 0x18, v18 = 0;
            if (i2c_master_transmit_receive(axp, &r18, 1, &v18, 1, 50) == ESP_OK && ((v18 & 0x0A) != 0x0A)) {
                uint8_t w18[2] = { 0x18, (uint8_t)(v18 | 0x0A) };
                i2c_master_transmit(axp, w18, 2, 50);
            }
            // Ensure VBAT ADC channel (0x30 bit0) is enabled so fuel gauge updates continuously
            uint8_t r30 = 0x30, v30 = 0;
            if (i2c_master_transmit_receive(axp, &r30, 1, &v30, 1, 50) == ESP_OK && !(v30 & 0x01)) {
                uint8_t w30[2] = { 0x30, (uint8_t)(v30 | 0x01) };
                i2c_master_transmit(axp, w30, 2, 50);
            }
            // Raise constant-current charge current (0x62) from 100mA default to 300mA (0x09) & 4.2V (0x64=0x03)
            uint8_t w62[2] = { 0x62, 0x09 }; // 300mA safe fast charge for 1.75C LiPo
            uint8_t w64[2] = { 0x64, 0x03 }; // 4.2V termination voltage
            i2c_master_transmit(axp, w62, 2, 50);
            i2c_master_transmit(axp, w64, 2, 50);
        }
    }

    bool pressed = false;
    bool voice_active = false;
    int64_t press_ms = 0;
    int pwr_tick = 0;
    int bat_tick = 200; // trigger immediate first battery read
    int last_bat_pct = -2;
    bool last_bat_chg = false;
    while (1) {
        bool down = (gpio_get_level(GPIO_NUM_0) == 0);
        int64_t now = esp_timer_get_time() / 1000;
        if (down && !pressed) {
            vTaskDelay(pdMS_TO_TICKS(35));
            if (gpio_get_level(GPIO_NUM_0) == 0) {
                pressed = true;
                voice_active = false;
                press_ms = esp_timer_get_time() / 1000;
            }
        } else if (down && pressed && !voice_active) {
            if (now - press_ms >= 350) {
                voice_active = true;
                ui_round_notify_activity();
                ESP_LOGI(TAG, "Side button HELD -> voice start");
                post_cmd_urgent(CMD_VOICE_START, 0, 0);
            }
        } else if (!down && pressed) {
            vTaskDelay(pdMS_TO_TICKS(35));
            if (gpio_get_level(GPIO_NUM_0) != 0) {
                pressed = false;
                ui_round_notify_activity();
                if (voice_active) {
                    voice_active = false;
                    ESP_LOGI(TAG, "Side button RELEASED -> voice stop");
                    post_cmd_urgent(CMD_VOICE_STOP, 0, 0);
                } else {
                    ESP_LOGI(TAG, "Side button SHORT CLICK -> toggle play/pause");
                    post_cmd_urgent(CMD_TOGGLE_PLAY, 0, 0);
                }
            }
        }

        // Poll AXP2101 PWR key short-press every ~100ms
        if (axp && (++pwr_tick >= 4)) {
            pwr_tick = 0;
            uint8_t reg = 0x49, sts = 0;
            if (i2c_master_transmit_receive(axp, &reg, 1, &sts, 1, 50) == ESP_OK && (sts & 0x08)) {
                uint8_t clr[2] = { 0x49, (uint8_t)(sts & 0x08) };
                i2c_master_transmit(axp, clr, 2, 50);
                ui_round_notify_activity();
                ESP_LOGI(TAG, "PWR button SHORT CLICK -> go back");
                post_cmd_urgent(CMD_GO_BACK, 0, 0);
            }
        }

        // Poll AXP2101 battery SOC (0xA4), VBAT (0x34/0x35) & charging status (0x00/0x01) every ~5s
        if (axp && (++bat_tick >= 200)) {
            bat_tick = 0;
            uint8_t r0 = 0x00, r1 = 0x01, ra4 = 0xA4, r34 = 0x34;
            uint8_t st1 = 0, st2 = 0, soc = 0, vbuf[2] = {0};
            if (i2c_master_transmit_receive(axp, &r0, 1, &st1, 1, 50) == ESP_OK &&
                i2c_master_transmit_receive(axp, &r1, 1, &st2, 1, 50) == ESP_OK &&
                i2c_master_transmit_receive(axp, &ra4, 1, &soc, 1, 50) == ESP_OK) {
                int vbat_mv = 0;
                if (i2c_master_transmit_receive(axp, &r34, 1, vbuf, 2, 50) == ESP_OK) {
                    vbat_mv = ((int)(vbuf[0] & 0x3F) << 8) | vbuf[1];
                }
                bool vbus_good = (st1 & 0x20) != 0;
                bool bat_present = (st1 & 0x08) != 0;
                // Treat USB power connected (VBUS good) as on-charger (covers both active charging & 100% CHG_DONE)
                bool charging = vbus_good;
                int pct = (bat_present && soc <= 100) ? (int)soc : -1;
                if (pct != last_bat_pct || charging != last_bat_chg) {
                    if (ui_round_update_battery(pct, charging)) {
                        last_bat_pct = pct;
                        last_bat_chg = charging;
                        ESP_LOGI(TAG, "AXP2101 battery: %d%% (%dmV) charging=%d (st1=0x%02x st2=0x%02x)",
                                 pct, vbat_mv, (int)charging, st1, st2);
                    }
                }
            }
        }
        vTaskDelay(pdMS_TO_TICKS(25));
    }
}

void app_main(void) {
    ESP_LOGW(TAG, "BOOT reset_reason=%d free_internal=%u", (int)esp_reset_reason(),
             (unsigned)heap_caps_get_free_size(MALLOC_CAP_INTERNAL));
    esp_err_t ret = nvs_flash_init();
    if (ret == ESP_ERR_NVS_NO_FREE_PAGES || ret == ESP_ERR_NVS_NEW_VERSION_FOUND) {
        ESP_ERROR_CHECK(nvs_flash_erase());
        ret = nvs_flash_init();
    }
    ESP_ERROR_CHECK(ret);

    load_settings_nvs();
    s_cmd_q = xQueueCreate(16, sizeof(app_cmd_t));
    s_books = heap_caps_calloc(MAX_BOOKS, sizeof(book_item_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    s_fav_books = heap_caps_calloc(MAX_BOOKS, sizeof(book_item_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    s_search_books = heap_caps_calloc(MAX_BOOKS, sizeof(book_item_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    s_playlists = heap_caps_calloc(MAX_PLAYLISTS, sizeof(playlist_item_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    s_pl_books = heap_caps_calloc(MAX_BOOKS, sizeof(book_item_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    s_chapters = heap_caps_calloc(MAX_CHAPTERS, sizeof(chapter_item_t), MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);

    // Start Wi-Fi FIRST while internal DMA SRAM is clean & unfragmented (connects in parallel with LCD init!)
    wifi_manager_init(APP_WIFI_SSID, APP_WIFI_PASS);

    // Start Waveshare 1.75" 466x466 CO5300 AMOLED + CST9217 Touch + LVGL 9.4 (direct 22KB DMA buffer)
    start_display_low_dma();
    bsp_display_brightness_set(s_state.brightness);

    // Init local ES8311 speaker + ES7210 mic (apply persisted NVS volume)
    local_player_init(cb_local_ended);
    local_player_set_volume(s_state.volume);

    // Zero-copy embedded Chinese font from Flash XIP
    size_t font_sz = 0;
    const uint8_t *font_buf = get_embedded_font(&font_sz);

    ui_callbacks_t cbs = {
        .on_toggle_play = cb_toggle_play,
        .on_prev_chapter = cb_prev_chap,
        .on_next_chapter = cb_next_chap,
        .on_seek_percent = cb_seek_pct,
        .on_select_book = cb_sel_book,
        .on_select_playlist = cb_sel_pl,
        .on_select_playlist_book = cb_sel_pl_book,
        .on_back_playlists = cb_back_pls,
        .on_select_chapter = cb_sel_chap,
        .on_switch_shelf_tab = cb_tab,
        .on_toggle_output = cb_output,
        .on_toggle_favorite = cb_toggle_fav,
        .on_set_volume = cb_vol,
        .on_set_sleep = cb_sleep,
        .on_set_brightness = cb_bright,
        .on_voice_start = cb_voice_start,
        .on_voice_stop = cb_voice_stop,
    };
    ui_round_init(&cbs, font_buf, font_sz);

    xTaskCreatePinnedToCore(app_worker_task, "app_worker", 10240, NULL, 4, NULL, 0);
    xTaskCreatePinnedToCore(side_button_task, "side_btn", 3072, NULL, 5, NULL, 0);
}
