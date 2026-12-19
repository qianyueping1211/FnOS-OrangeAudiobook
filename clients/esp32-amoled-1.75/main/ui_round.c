#include "ui_round.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "lvgl.h"
#include "bsp/esp-bsp.h"
#include "esp_heap_caps.h"
#include "esp_log.h"

static const char *TAG = "ui_round";

// AMOLED-Calibrated Apple Watch Obsidian Palette (tuned for Waveshare CO5300 gamma)
#define C_BG         lv_color_hex(0x000000)
#define C_CARD       lv_color_hex(0x0E0E10)
#define C_CARD_RIM   lv_color_hex(0x222226)
#define C_CARD2      lv_color_hex(0x1A1A1E)
#define C_ORANGE     lv_color_hex(0xFF5500)
#define C_ORANGE_BG  lv_color_hex(0x1F0C02)
#define C_ORANGE_SUB lv_color_hex(0xFFD6BE)
#define C_BLUE       lv_color_hex(0x0A84FF)
#define C_BLUE_SUB   lv_color_hex(0xCFE6FF)
#define C_GREEN      lv_color_hex(0x28CD41)
#define C_WHITE      lv_color_hex(0xF2F2F7)
#define C_TEXT2      lv_color_hex(0x8E8E93)
#define C_TEXT3      lv_color_hex(0x545458)
#define C_TRACK      lv_color_hex(0x161618)
#define C_DOT_OFF    lv_color_hex(0x2C2C2E)

static ui_callbacks_t s_cbs;

static lv_font_t *s_font_xs = NULL; // 17px (crisp Chinese strokes on 326 PPI AMOLED)
static lv_font_t *s_font_sm = NULL; // 18px
static lv_font_t *s_font_md = NULL; // 22px
static lv_font_t *s_font_lg = NULL; // 32px
static bool (*s_orig_get_glyph_dsc)(const lv_font_t *, lv_font_glyph_dsc_t *, uint32_t, uint32_t) = NULL;

// Guard against LVGL 9.4 lv_tiny_ttf kerning-cache adv_w corruption that merges adjacent CJK glyphs
static bool cjk_safe_get_glyph_dsc(const lv_font_t *font, lv_font_glyph_dsc_t *dsc_out,
                                   uint32_t letter, uint32_t letter_next) {
    if (!s_orig_get_glyph_dsc || !s_orig_get_glyph_dsc(font, dsc_out, letter, letter_next)) {
        return false;
    }
    if (letter >= 0x3000) {
        uint16_t min_adv = (uint16_t)font->line_height;
        if (dsc_out->box_w + 2 > min_adv) min_adv = (uint16_t)(dsc_out->box_w + 2);
        if (dsc_out->adv_w < min_adv) dsc_out->adv_w = min_adv;
    }
    return true;
}

static lv_font_t *create_cjk_font(const uint8_t *data, size_t size, int32_t px, size_t cache_sz) {
    lv_font_t *f = lv_tiny_ttf_create_data_ex(data, size, px, LV_FONT_KERNING_NORMAL, cache_sz);
    if (f) {
        if (!s_orig_get_glyph_dsc) s_orig_get_glyph_dsc = f->get_glyph_dsc;
        f->get_glyph_dsc = cjk_safe_get_glyph_dsc;
    }
    return f;
}

// Root + 4-page horizontal swipe tileview
static lv_obj_t *s_root       = NULL;
static lv_obj_t *s_tv         = NULL;
static lv_obj_t *s_tile[4]    = {NULL}; // 0:Player, 1:Shelf, 2:Playlists, 3:Control Center
static lv_obj_t *s_dots[4]    = {NULL};

// Tile 0: Apple Watch Minimalist Dial Player
static lv_obj_t *s_arc_prog   = NULL;
static lv_obj_t *s_pill_fav   = NULL;
static lv_obj_t *s_dot_out    = NULL;
static lv_obj_t *s_lbl_out    = NULL;
static lv_obj_t *s_lbl_book   = NULL;
static lv_obj_t *s_lbl_chap   = NULL;
static lv_obj_t *s_lbl_time   = NULL;
static lv_obj_t *s_lbl_play   = NULL;
static lv_obj_t *s_btn_fav    = NULL;
static lv_obj_t *s_lbl_vol_p  = NULL;
static bool      s_ui_playing = false;
static char      s_cur_book_id[MAX_ID_LEN] = {0};

// Tile 1: Bookshelf
static lv_obj_t *s_tab_btns[3] = {NULL};
static lv_obj_t *s_shelf_list  = NULL;
static shelf_tab_t s_active_tab = SHELF_RECENT;

// Tile 2: Playlists
static lv_obj_t *s_pl_header   = NULL;
static lv_obj_t *s_pl_sub      = NULL;
static lv_obj_t *s_pl_back     = NULL;
static lv_obj_t *s_pl_list     = NULL;
static bool      s_pl_in_detail = false;

// Tile 3: Apple Watch 2x2 Control Center
static lv_obj_t *s_cc_wifi_dot = NULL;
static lv_obj_t *s_cc_wifi_lbl = NULL;
static lv_obj_t *s_cc_bat_ico  = NULL;
static lv_obj_t *s_cc_bat_lbl  = NULL;
static lv_obj_t *s_cc_out      = NULL;
static lv_obj_t *s_cc_out_ico  = NULL;
static lv_obj_t *s_cc_out_tit  = NULL;
static lv_obj_t *s_cc_out_sub  = NULL;
static lv_obj_t *s_cc_slp      = NULL;
static lv_obj_t *s_cc_slp_sub  = NULL;
static lv_obj_t *s_cc_vol_tit  = NULL;
static lv_obj_t *s_cc_vol_bar  = NULL;
static lv_obj_t *s_cc_brt_tit  = NULL;
static lv_obj_t *s_cc_brt_bar  = NULL;

// Overlays: Chapter Picker + Side-Button Voice Listening + Charging Lock Screen
static lv_obj_t *s_chap_ovl    = NULL;
static lv_obj_t *s_chap_title  = NULL;
static lv_obj_t *s_chap_list   = NULL;
static lv_obj_t *s_voice_ovl   = NULL;
static lv_obj_t *s_lbl_voice   = NULL;
static lv_obj_t *s_voice_bars[5] = {NULL};
static lv_obj_t *s_chg_ovl     = NULL;
static lv_obj_t *s_chg_arc     = NULL;
static lv_obj_t *s_chg_pct     = NULL;
static lv_obj_t *s_chg_sub     = NULL;
static lv_obj_t *s_sleep_ovl   = NULL;

static int s_cur_vol = 60;
static int s_cur_bright = 80;
static int s_cur_sleep = 0;
static int s_cur_dur_sec = 0;
static bool s_arc_dragging = false;
static output_mode_t s_cur_out = OUTPUT_DLNA;
static int s_active_col = 0;
static bool s_screen_dimmed = false;
static int s_bat_pct = -1;
static bool s_bat_charging = false;

static void set_list_titles_scroll(lv_obj_t *list, bool enable) {
    if (!list) return;
    uint32_t cnt = lv_obj_get_child_count(list);
    for (uint32_t i = 0; i < cnt; i++) {
        lv_obj_t *card = lv_obj_get_child(list, i);
        if (!card) continue;
        uint32_t cc = lv_obj_get_child_count(card);
        for (uint32_t j = 0; j < cc; j++) {
            lv_obj_t *ch = lv_obj_get_child(card, j);
            if (ch && lv_obj_check_type(ch, &lv_label_class)) {
                lv_label_set_long_mode(ch, enable ? LV_LABEL_LONG_SCROLL_CIRCULAR : LV_LABEL_LONG_CLIP);
                break; // First label is the title
            }
        }
    }
}

static void sync_tile_marquee(int col) {
    s_active_col = col;
    if (s_lbl_book) lv_label_set_long_mode(s_lbl_book, col == 0 ? LV_LABEL_LONG_SCROLL_CIRCULAR : LV_LABEL_LONG_CLIP);
    if (s_lbl_chap) lv_label_set_long_mode(s_lbl_chap, col == 0 ? LV_LABEL_LONG_SCROLL_CIRCULAR : LV_LABEL_LONG_CLIP);
    set_list_titles_scroll(s_shelf_list, col == 1);
    set_list_titles_scroll(s_pl_list, col == 2 && s_pl_in_detail);
}

static void refresh_chg_overlay_visuals(void) {
    if (!s_chg_ovl) return;
    int pct = (s_bat_pct < 0) ? 0 : (s_bat_pct > 100 ? 100 : s_bat_pct);
    if (s_chg_arc) lv_arc_set_value(s_chg_arc, pct);
    if (s_chg_pct) {
        char buf[16];
        if (s_bat_pct < 0) snprintf(buf, sizeof(buf), "--%%");
        else snprintf(buf, sizeof(buf), "%d%%", pct);
        lv_label_set_text(s_chg_pct, buf);
    }
    if (s_chg_sub) {
        lv_label_set_text(s_chg_sub, (s_bat_pct >= 100) ? "已充满" : "正在充电");
    }
}

static void on_chg_ovl_wake(lv_event_t *e) {
    (void)e;
    if (s_chg_ovl) lv_obj_add_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN);
    if (s_sleep_ovl) lv_obj_add_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN);
    if (s_screen_dimmed) {
        s_screen_dimmed = false;
        bsp_display_brightness_set(s_cur_bright);
    }
    lv_display_trigger_activity(NULL);
}

static void amoled_idle_timer_cb(lv_timer_t *t) {
    (void)t;
    uint32_t idle_ms = lv_display_get_inactive_time(NULL);
    bool voice_open = (s_voice_ovl && !lv_obj_has_flag(s_voice_ovl, LV_OBJ_FLAG_HIDDEN));
    bool chg_idle = s_bat_charging && !s_ui_playing && !voice_open;

    // 1. Charging + not playing + idle >= 15s -> Apple Watch Nightstand Charging Lock Screen
    if (chg_idle && idle_ms >= 15000) {
        if (s_sleep_ovl && !lv_obj_has_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN)) {
            lv_obj_add_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN);
        }
        if (s_chg_ovl && lv_obj_has_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN)) {
            refresh_chg_overlay_visuals();
            lv_obj_remove_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN);
            lv_obj_move_foreground(s_chg_ovl);
            ESP_LOGI(TAG, "Nightstand charging lock screen ON (%d%%)", s_bat_pct);
        }
        if (!s_screen_dimmed) {
            s_screen_dimmed = true;
            bsp_display_brightness_set(20);
        }
        return;
    }

    if (s_chg_ovl && !lv_obj_has_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN)) {
        lv_obj_add_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN);
    }

    // 2. Playing or Paused + idle >= 15s -> Full AMOLED screen-off (0% brightness + black wake shield)
    if (!voice_open && idle_ms >= 15000) {
        if (s_sleep_ovl && lv_obj_has_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN)) {
            lv_obj_remove_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN);
            lv_obj_move_foreground(s_sleep_ovl);
        }
        if (!s_screen_dimmed) {
            s_screen_dimmed = true;
            bsp_display_brightness_set(0);
        }
        return;
    }

    if (s_sleep_ovl && !lv_obj_has_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN)) {
        lv_obj_add_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN);
    }
    if (s_screen_dimmed) {
        s_screen_dimmed = false;
        bsp_display_brightness_set(s_cur_bright);
    }
}

static const lv_font_t *fxs(void) { return s_font_xs ? s_font_xs : &lv_font_montserrat_14; }
static const lv_font_t *fsm(void) { return s_font_sm ? s_font_sm : &lv_font_montserrat_16; }
static const lv_font_t *fmd(void) { return s_font_md ? s_font_md : &lv_font_montserrat_20; }
static const lv_font_t *flg(void) { return s_font_lg ? s_font_lg : &lv_font_montserrat_28; }

static void fmt_mmss(int sec, char *buf, size_t len) {
    if (sec < 0) sec = 0;
    snprintf(buf, len, "%02d:%02d", sec / 60, sec % 60);
}

static void style_flat_btn(lv_obj_t *btn, lv_color_t bg, int w, int h, int radius) {
    lv_obj_set_size(btn, w, h);
    lv_obj_set_style_bg_color(btn, bg, 0);
    lv_obj_set_style_bg_opa(btn, LV_OPA_COVER, 0);
    lv_obj_set_style_bg_color(btn, C_CARD2, LV_STATE_PRESSED);
    lv_obj_set_style_radius(btn, radius, 0);
    lv_obj_set_style_border_width(btn, 1, 0);
    lv_obj_set_style_border_color(btn, C_CARD_RIM, 0);
    lv_obj_set_style_shadow_width(btn, 0, 0);
    lv_obj_set_style_pad_all(btn, 0, 0);
}

static void update_page_dots(int col) {
    for (int i = 0; i < 4; i++) {
        if (!s_dots[i]) continue;
        bool act = (i == col);
        lv_obj_set_size(s_dots[i], act ? 18 : 6, 6);
        lv_obj_set_style_bg_color(s_dots[i], act ? C_WHITE : C_DOT_OFF, 0);
    }
}

static void on_tile_changed(lv_event_t *e) {
    lv_obj_t *act = lv_tileview_get_tile_active(s_tv);
    for (int i = 0; i < 4; i++) {
        if (act == s_tile[i]) { update_page_dots(i); sync_tile_marquee(i); break; }
    }
}

// ── Event Callbacks ─────────────────────────────────────────────────────

static void on_play_click(lv_event_t *e) {
    s_ui_playing = !s_ui_playing;
    if (s_lbl_play) lv_label_set_text(s_lbl_play, s_ui_playing ? LV_SYMBOL_PAUSE : LV_SYMBOL_PLAY);
    if (s_cbs.on_toggle_play) s_cbs.on_toggle_play();
}
static void on_prev_click(lv_event_t *e) { if (s_cbs.on_prev_chapter) s_cbs.on_prev_chapter(); }
static void on_next_click(lv_event_t *e) { if (s_cbs.on_next_chapter) s_cbs.on_next_chapter(); }

static void on_open_chapters(lv_event_t *e)  { lv_obj_remove_flag(s_chap_ovl, LV_OBJ_FLAG_HIDDEN); }
static void on_close_chapters(lv_event_t *e) { lv_obj_add_flag(s_chap_ovl, LV_OBJ_FLAG_HIDDEN); }

static void on_chapter_click(lv_event_t *e) {
    int idx = (int)(intptr_t)lv_event_get_user_data(e);
    if (s_cbs.on_select_chapter) s_cbs.on_select_chapter(idx);
    lv_obj_add_flag(s_chap_ovl, LV_OBJ_FLAG_HIDDEN);
}

static void on_tab_click(lv_event_t *e) {
    s_active_tab = (shelf_tab_t)(intptr_t)lv_event_get_user_data(e);
    for (int i = 0; i < 3; i++) {
        bool act = (i == (int)s_active_tab);
        lv_obj_set_style_bg_color(s_tab_btns[i], act ? C_ORANGE : C_CARD, 0);
        lv_obj_set_style_border_width(s_tab_btns[i], act ? 0 : 0, 0);
        lv_obj_t *l = lv_obj_get_child(s_tab_btns[i], 0);
        if (l) lv_obj_set_style_text_color(l, act ? C_WHITE : C_TEXT2, 0);
    }
    lv_obj_clean(s_shelf_list);
    if (s_active_tab != SHELF_ALL) {
        lv_obj_t *ld = lv_label_create(s_shelf_list);
        lv_obj_set_style_text_font(ld, fmd(), 0);
        lv_obj_set_style_text_color(ld, C_TEXT2, 0);
        lv_label_set_text(ld, "加载中...");
    }
    if (s_cbs.on_switch_shelf_tab) s_cbs.on_switch_shelf_tab(s_active_tab);
}

static void on_book_click(lv_event_t *e) {
    int idx = (int)(intptr_t)lv_event_get_user_data(e);
    if (s_cbs.on_select_book) s_cbs.on_select_book(idx, s_active_tab);
    lv_tileview_set_tile_by_index(s_tv, 0, 0, LV_ANIM_OFF);
    update_page_dots(0);
}

static void on_pl_click(lv_event_t *e) {
    if (s_cbs.on_select_playlist) s_cbs.on_select_playlist((int)(intptr_t)lv_event_get_user_data(e));
}

static void on_pl_book_click(lv_event_t *e) {
    if (s_cbs.on_select_playlist_book) s_cbs.on_select_playlist_book((int)(intptr_t)lv_event_get_user_data(e));
    lv_tileview_set_tile_by_index(s_tv, 0, 0, LV_ANIM_OFF);
    update_page_dots(0);
}

static void on_pl_back_click(lv_event_t *e) {
    if (s_cbs.on_back_playlists) s_cbs.on_back_playlists();
}

static void apply_cc_out_visual(bool is_dlna) {
    if (!s_cc_out) return;
    lv_obj_set_style_bg_color(s_cc_out, is_dlna ? C_BLUE : C_CARD, 0);
    lv_obj_set_style_border_color(s_cc_out, is_dlna ? C_BLUE : C_CARD_RIM, 0);
    lv_obj_set_style_text_color(s_cc_out_ico, C_WHITE, 0);
    lv_obj_set_style_text_color(s_cc_out_tit, C_WHITE, 0);
    lv_obj_set_style_text_color(s_cc_out_sub, is_dlna ? C_BLUE_SUB : C_TEXT2, 0);
    lv_label_set_text(s_cc_out_tit, is_dlna ? "音箱播放" : "本机播放");
    lv_label_set_text(s_cc_out_sub, is_dlna ? "小爱音箱" : "板载扬声器");
}

static void on_fav_toggle(lv_event_t *e) {
    (void)e;
    if (s_cbs.on_toggle_favorite) s_cbs.on_toggle_favorite();
}

static void on_cc_out_toggle(lv_event_t *e) {
    s_cur_out = (s_cur_out == OUTPUT_DLNA) ? OUTPUT_LOCAL : OUTPUT_DLNA;
    apply_cc_out_visual(s_cur_out == OUTPUT_DLNA);
    if (s_cbs.on_toggle_output) s_cbs.on_toggle_output(s_cur_out);
}

static void on_cc_sleep_cycle(lv_event_t *e) {
    if (s_cur_sleep == 0) s_cur_sleep = 15;
    else if (s_cur_sleep == 15) s_cur_sleep = 30;
    else if (s_cur_sleep == 30) s_cur_sleep = -1;
    else s_cur_sleep = 0;
    if (s_cbs.on_set_sleep) s_cbs.on_set_sleep(s_cur_sleep);
}

static void on_cc_vol_step(lv_event_t *e) {
    lv_obj_t *btn = lv_event_get_target(e);
    lv_point_t p = {0};
    lv_indev_t *in = lv_indev_active();
    if (in) lv_indev_get_point(in, &p);
    lv_area_t a;
    lv_obj_get_coords(btn, &a);
    int mid = (a.x1 + a.x2) / 2;
    s_cur_vol += (p.x < mid) ? -10 : 10;
    if (s_cur_vol < 0) s_cur_vol = 0;
    if (s_cur_vol > 100) s_cur_vol = 100;
    if (s_cbs.on_set_volume) s_cbs.on_set_volume(s_cur_vol);
}

static void on_cc_brt_step(lv_event_t *e) {
    lv_obj_t *btn = lv_event_get_target(e);
    lv_point_t p = {0};
    lv_indev_t *in = lv_indev_active();
    if (in) lv_indev_get_point(in, &p);
    lv_area_t a;
    lv_obj_get_coords(btn, &a);
    int mid = (a.x1 + a.x2) / 2;
    s_cur_bright += (p.x < mid) ? -15 : 15;
    if (s_cur_bright < 10) s_cur_bright = 10;
    if (s_cur_bright > 100) s_cur_bright = 100;
    if (s_cbs.on_set_brightness) s_cbs.on_set_brightness(s_cur_bright);
}

static void on_cc_reconnect(lv_event_t *e) {
    if (s_cbs.on_toggle_output) s_cbs.on_toggle_output(s_cur_out);
}

static void on_arc_pressed(lv_event_t *e) {
    (void)e;
    s_arc_dragging = true;
}

static void on_arc_changed(lv_event_t *e) {
    (void)e;
    if (!s_arc_prog || !s_lbl_time || s_cur_dur_sec <= 0) return;
    int val = (int)lv_arc_get_value(s_arc_prog);
    int target = (int)((int64_t)s_cur_dur_sec * val / 1000);
    char t1[16], t2[16], tbuf[44];
    fmt_mmss(target, t1, sizeof(t1));
    fmt_mmss(s_cur_dur_sec, t2, sizeof(t2));
    snprintf(tbuf, sizeof(tbuf), "%s  /  %s", t1, t2);
    lv_label_set_text(s_lbl_time, tbuf);
}

static void on_arc_released(lv_event_t *e) {
    (void)e;
    s_arc_dragging = false;
    if (!s_arc_prog || s_cur_dur_sec <= 0) return;
    int pct = (int)lv_arc_get_value(s_arc_prog) / 10;
    if (pct < 0) pct = 0;
    if (pct > 99) pct = 99;
    if (s_cbs.on_seek_percent) s_cbs.on_seek_percent(pct);
}

// ── Screen 01: 播放表盘 (Apple Watch Now Playing Minimalist) ────────────

static void build_tile_player(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    // Outer 444x444 interactive Apple Watch progress ring (ADV_HITTEST: rim drags seek, center still swipes!)
    s_arc_prog = lv_arc_create(parent);
    lv_obj_set_size(s_arc_prog, 444, 444);
    lv_obj_center(s_arc_prog);
    lv_arc_set_rotation(s_arc_prog, 270);
    lv_arc_set_bg_angles(s_arc_prog, 0, 360);
    lv_arc_set_range(s_arc_prog, 0, 1000);
    lv_arc_set_value(s_arc_prog, 0);
    lv_obj_add_flag(s_arc_prog, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(s_arc_prog, LV_OBJ_FLAG_ADV_HITTEST);
    lv_obj_remove_flag(s_arc_prog, LV_OBJ_FLAG_GESTURE_BUBBLE);
    lv_obj_remove_flag(s_arc_prog, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);
    lv_obj_set_ext_click_area(s_arc_prog, 14);
    lv_obj_set_style_arc_width(s_arc_prog, 7, LV_PART_MAIN);
    lv_obj_set_style_arc_color(s_arc_prog, C_TRACK, LV_PART_MAIN);
    lv_obj_set_style_arc_width(s_arc_prog, 7, LV_PART_INDICATOR);
    lv_obj_set_style_arc_color(s_arc_prog, C_ORANGE, LV_PART_INDICATOR);
    lv_obj_set_style_arc_rounded(s_arc_prog, true, LV_PART_INDICATOR);
    lv_obj_set_style_bg_color(s_arc_prog, C_WHITE, LV_PART_KNOB);
    lv_obj_set_style_bg_opa(s_arc_prog, LV_OPA_COVER, LV_PART_KNOB);
    lv_obj_set_style_pad_all(s_arc_prog, 4, LV_PART_KNOB);
    lv_obj_add_event_cb(s_arc_prog, on_arc_pressed, LV_EVENT_PRESSED, NULL);
    lv_obj_add_event_cb(s_arc_prog, on_arc_changed, LV_EVENT_VALUE_CHANGED, NULL);
    lv_obj_add_event_cb(s_arc_prog, on_arc_released, LV_EVENT_RELEASED, NULL);

    // Top minimal floating watchOS status indicator (no chunky box, no duplicate button!)
    s_pill_fav = lv_obj_create(parent);
    lv_obj_set_size(s_pill_fav, LV_SIZE_CONTENT, 24);
    lv_obj_set_style_bg_opa(s_pill_fav, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_pill_fav, 0, 0);
    lv_obj_set_style_pad_all(s_pill_fav, 0, 0);
    lv_obj_set_flex_flow(s_pill_fav, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(s_pill_fav, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(s_pill_fav, 6, 0);
    lv_obj_align(s_pill_fav, LV_ALIGN_TOP_MID, 0, 44);
    lv_obj_remove_flag(s_pill_fav, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_remove_flag(s_pill_fav, LV_OBJ_FLAG_CLICKABLE);

    s_dot_out = lv_obj_create(s_pill_fav);
    lv_obj_set_size(s_dot_out, 6, 6);
    lv_obj_set_style_radius(s_dot_out, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(s_dot_out, C_GREEN, 0);
    lv_obj_set_style_border_width(s_dot_out, 0, 0);

    s_lbl_out = lv_label_create(s_pill_fav);
    lv_obj_set_style_text_font(s_lbl_out, fxs(), 0);
    lv_obj_set_style_text_color(s_lbl_out, C_TEXT2, 0);
    lv_label_set_text(s_lbl_out, "连接中...");

    // Tappable Book Title + Chapter header block (centered with generous circular safe-area!)
    lv_obj_t *hdr_btn = lv_button_create(parent);
    lv_obj_set_size(hdr_btn, 310, 82);
    lv_obj_set_style_bg_opa(hdr_btn, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(hdr_btn, 0, 0);
    lv_obj_set_style_shadow_width(hdr_btn, 0, 0);
    lv_obj_set_style_pad_all(hdr_btn, 0, 0);
    lv_obj_align(hdr_btn, LV_ALIGN_TOP_MID, 0, 82);
    lv_obj_add_event_cb(hdr_btn, on_open_chapters, LV_EVENT_CLICKED, NULL);

    s_lbl_book = lv_label_create(hdr_btn);
    lv_obj_set_width(s_lbl_book, 300);
    lv_obj_set_height(s_lbl_book, LV_SIZE_CONTENT);
    lv_label_set_long_mode(s_lbl_book, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_style_text_align(s_lbl_book, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_lbl_book, flg(), 0);
    lv_obj_set_style_text_color(s_lbl_book, C_WHITE, 0);
    lv_label_set_text(s_lbl_book, "橙子听书");
    lv_obj_align(s_lbl_book, LV_ALIGN_TOP_MID, 0, 2);

    s_lbl_chap = lv_label_create(hdr_btn);
    lv_obj_set_width(s_lbl_chap, 290);
    lv_obj_set_height(s_lbl_chap, LV_SIZE_CONTENT);
    lv_label_set_long_mode(s_lbl_chap, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_style_text_align(s_lbl_chap, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_lbl_chap, fsm(), 0);
    lv_obj_set_style_text_color(s_lbl_chap, C_TEXT2, 0);
    lv_label_set_text(s_lbl_chap, "正在加载...");
    lv_obj_align(s_lbl_chap, LV_ALIGN_BOTTOM_MID, 0, -4);

    // Minimal time readout (y = 174)
    s_lbl_time = lv_label_create(parent);
    lv_obj_set_style_text_font(s_lbl_time, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lbl_time, C_TEXT3, 0);
    lv_label_set_text(s_lbl_time, "00:00  /  00:00");
    lv_obj_align(s_lbl_time, LV_ALIGN_TOP_MID, 0, 174);

    // Hero Transport Row (68 / 100 / 68 Obsidian & Warm Tangerine)
    lv_obj_t *b_prev = lv_button_create(parent);
    style_flat_btn(b_prev, C_CARD, 68, 68, LV_RADIUS_CIRCLE);
    lv_obj_align(b_prev, LV_ALIGN_TOP_MID, -124, 232);
    lv_obj_add_event_cb(b_prev, on_prev_click, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lp = lv_label_create(b_prev);
    lv_obj_set_style_text_font(lp, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(lp, C_WHITE, 0);
    lv_label_set_text(lp, LV_SYMBOL_PREV);
    lv_obj_center(lp);

    lv_obj_t *b_play = lv_button_create(parent);
    style_flat_btn(b_play, C_ORANGE, 100, 100, LV_RADIUS_CIRCLE);
    lv_obj_set_style_border_width(b_play, 0, 0);
    lv_obj_align(b_play, LV_ALIGN_TOP_MID, 0, 216);
    lv_obj_add_event_cb(b_play, on_play_click, LV_EVENT_CLICKED, NULL);
    s_lbl_play = lv_label_create(b_play);
    lv_obj_set_style_text_font(s_lbl_play, &lv_font_montserrat_28, 0);
    lv_obj_set_style_text_color(s_lbl_play, C_WHITE, 0);
    lv_label_set_text(s_lbl_play, LV_SYMBOL_PLAY);
    lv_obj_center(s_lbl_play);

    lv_obj_t *b_next = lv_button_create(parent);
    style_flat_btn(b_next, C_CARD, 68, 68, LV_RADIUS_CIRCLE);
    lv_obj_align(b_next, LV_ALIGN_TOP_MID, 124, 232);
    lv_obj_add_event_cb(b_next, on_next_click, LV_EVENT_CLICKED, NULL);
    lv_obj_t *ln = lv_label_create(b_next);
    lv_obj_set_style_text_font(ln, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(ln, C_WHITE, 0);
    lv_label_set_text(ln, LV_SYMBOL_NEXT);
    lv_obj_center(ln);

    // Bottom sleek obsidian pills: 章节 + 收藏 (enlarged 124x50 + ext_click_area for effortless thumb taps)
    lv_obj_t *b_chap = lv_button_create(parent);
    style_flat_btn(b_chap, C_CARD, 124, 50, 25);
    lv_obj_align(b_chap, LV_ALIGN_TOP_MID, -68, 346);
    lv_obj_set_ext_click_area(b_chap, 10);
    lv_obj_add_event_cb(b_chap, on_open_chapters, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lch = lv_label_create(b_chap);
    lv_obj_set_style_text_font(lch, fmd(), 0);
    lv_obj_set_style_text_color(lch, C_WHITE, 0);
    lv_label_set_text(lch, "章节");
    lv_obj_center(lch);

    s_btn_fav = lv_button_create(parent);
    style_flat_btn(s_btn_fav, C_CARD, 124, 50, 25);
    lv_obj_align(s_btn_fav, LV_ALIGN_TOP_MID, 68, 346);
    lv_obj_set_ext_click_area(s_btn_fav, 10);
    lv_obj_add_event_cb(s_btn_fav, on_fav_toggle, LV_EVENT_CLICKED, NULL);
    s_lbl_vol_p = lv_label_create(s_btn_fav);
    lv_obj_set_style_text_font(s_lbl_vol_p, fmd(), 0);
    lv_obj_set_style_text_color(s_lbl_vol_p, C_WHITE, 0);
    lv_label_set_text(s_lbl_vol_p, "收藏");
    lv_obj_center(s_lbl_vol_p);
}

// ── Screen 02: 书架 (Apple Watch Segmented Pill + 326px Safe Cards) ─────

static void build_tile_shelf(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t *hdr = lv_label_create(parent);
    lv_obj_set_style_text_font(hdr, fmd(), 0);
    lv_obj_set_style_text_color(hdr, C_WHITE, 0);
    lv_label_set_text(hdr, "书架");
    lv_obj_align(hdr, LV_ALIGN_TOP_MID, 0, 26);

    // Unified Apple Watch Segmented Pill Container (280x36 at y = 62)
    lv_obj_t *seg = lv_obj_create(parent);
    lv_obj_set_size(seg, 280, 36);
    lv_obj_align(seg, LV_ALIGN_TOP_MID, 0, 62);
    lv_obj_set_style_bg_color(seg, C_CARD, 0);
    lv_obj_set_style_bg_opa(seg, LV_OPA_COVER, 0);
    lv_obj_set_style_radius(seg, 18, 0);
    lv_obj_set_style_border_width(seg, 0, 0);
    lv_obj_set_style_pad_all(seg, 4, 0);
    lv_obj_set_flex_flow(seg, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(seg, LV_FLEX_ALIGN_SPACE_BETWEEN, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_remove_flag(seg, LV_OBJ_FLAG_SCROLLABLE);

    const char *tabs[3] = { "最近", "搜索", "收藏" };
    for (int i = 0; i < 3; i++) {
        s_tab_btns[i] = lv_button_create(seg);
        style_flat_btn(s_tab_btns[i], i == 0 ? C_ORANGE : C_CARD, 88, 28, 14);
        lv_obj_add_event_cb(s_tab_btns[i], on_tab_click, LV_EVENT_CLICKED, (void *)(intptr_t)i);
        lv_obj_t *l = lv_label_create(s_tab_btns[i]);
        lv_obj_set_style_text_font(l, fxs(), 0);
        lv_obj_set_style_text_color(l, i == 0 ? C_BG : C_TEXT2, 0);
        lv_label_set_text(l, tabs[i]);
        lv_obj_center(l);
    }

    s_shelf_list = lv_obj_create(parent);
    lv_obj_set_size(s_shelf_list, 340, 306);
    lv_obj_align(s_shelf_list, LV_ALIGN_TOP_MID, 0, 110);
    lv_obj_set_scroll_dir(s_shelf_list, LV_DIR_VER);
    lv_obj_add_flag(s_shelf_list, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);
    lv_obj_set_scrollbar_mode(s_shelf_list, LV_SCROLLBAR_MODE_OFF);
    lv_obj_set_style_bg_opa(s_shelf_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_shelf_list, 0, 0);
    lv_obj_set_flex_flow(s_shelf_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(s_shelf_list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(s_shelf_list, 10, 0);
    lv_obj_set_style_pad_top(s_shelf_list, 4, 0);
    lv_obj_set_style_pad_bottom(s_shelf_list, 56, 0);
}

// ── Screen 03: 书单 (326px Safe Rounded Cards + Orange Count Badges) ────

static void build_tile_playlists(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    s_pl_header = lv_label_create(parent);
    lv_obj_set_width(s_pl_header, 220);
    lv_label_set_long_mode(s_pl_header, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(s_pl_header, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_pl_header, fmd(), 0);
    lv_obj_set_style_text_color(s_pl_header, C_WHITE, 0);
    lv_label_set_text(s_pl_header, "书单");
    lv_obj_align(s_pl_header, LV_ALIGN_TOP_MID, 0, 26);

    s_pl_sub = lv_label_create(parent);
    lv_obj_set_style_text_font(s_pl_sub, fxs(), 0);
    lv_obj_set_style_text_color(s_pl_sub, C_TEXT2, 0);
    lv_label_set_text(s_pl_sub, "精选合集");
    lv_obj_align(s_pl_sub, LV_ALIGN_TOP_MID, 0, 56);

    s_pl_back = lv_button_create(parent);
    style_flat_btn(s_pl_back, C_ORANGE_BG, 168, 44, 22);
    lv_obj_align(s_pl_back, LV_ALIGN_TOP_MID, 0, 54);
    lv_obj_set_ext_click_area(s_pl_back, 10);
    lv_obj_add_event_cb(s_pl_back, on_pl_back_click, LV_EVENT_CLICKED, NULL);
    lv_obj_add_flag(s_pl_back, LV_OBJ_FLAG_HIDDEN);
    lv_obj_t *lb = lv_label_create(s_pl_back);
    lv_obj_set_style_text_font(lb, fsm(), 0);
    lv_obj_set_style_text_color(lb, C_ORANGE, 0);
    lv_label_set_text(lb, "返回书单");
    lv_obj_center(lb);

    s_pl_list = lv_obj_create(parent);
    lv_obj_set_size(s_pl_list, 340, 310);
    lv_obj_align(s_pl_list, LV_ALIGN_TOP_MID, 0, 104);
    lv_obj_set_scroll_dir(s_pl_list, LV_DIR_VER);
    lv_obj_add_flag(s_pl_list, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);
    lv_obj_set_scrollbar_mode(s_pl_list, LV_SCROLLBAR_MODE_OFF);
    lv_obj_set_style_bg_opa(s_pl_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_pl_list, 0, 0);
    lv_obj_set_flex_flow(s_pl_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(s_pl_list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(s_pl_list, 12, 0);
    lv_obj_set_style_pad_top(s_pl_list, 4, 0);
    lv_obj_set_style_pad_bottom(s_pl_list, 56, 0);
}

// ── Screen 04: 控制中心 (Apple Watch 2x2 Squircle Grid) ─────────────────

static lv_obj_t *mk_bar_tile(lv_obj_t *parent, int x, int y, const char *sym, const char *title,
                             lv_color_t bar_col, lv_obj_t **tit_out, lv_obj_t **bar_out, lv_event_cb_t cb) {
    lv_obj_t *btn = lv_button_create(parent);
    style_flat_btn(btn, C_CARD, 150, 112, 26);
    lv_obj_align(btn, LV_ALIGN_TOP_MID, x, y);
    lv_obj_add_event_cb(btn, cb, LV_EVENT_CLICKED, NULL);

    lv_obj_t *ic = lv_label_create(btn);
    lv_obj_set_style_text_font(ic, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(ic, C_WHITE, 0);
    lv_label_set_text(ic, sym);
    lv_obj_align(ic, LV_ALIGN_TOP_MID, 0, 14);
    lv_obj_remove_flag(ic, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(ic, LV_OBJ_FLAG_EVENT_BUBBLE);

    lv_obj_t *t = lv_label_create(btn);
    lv_obj_set_style_text_font(t, fsm(), 0);
    lv_obj_set_style_text_color(t, C_WHITE, 0);
    lv_label_set_text(t, title);
    lv_obj_align(t, LV_ALIGN_TOP_MID, 0, 46);
    lv_obj_remove_flag(t, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(t, LV_OBJ_FLAG_EVENT_BUBBLE);

    // Subtle - / + hints flanking the bar (left half = -, right half = +)
    lv_obj_t *lm = lv_label_create(btn);
    lv_obj_set_style_text_font(lm, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lm, C_TEXT2, 0);
    lv_label_set_text(lm, "-");
    lv_obj_align(lm, LV_ALIGN_BOTTOM_LEFT, 14, -17);
    lv_obj_remove_flag(lm, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(lm, LV_OBJ_FLAG_EVENT_BUBBLE);

    lv_obj_t *lp = lv_label_create(btn);
    lv_obj_set_style_text_font(lp, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(lp, C_TEXT2, 0);
    lv_label_set_text(lp, "+");
    lv_obj_align(lp, LV_ALIGN_BOTTOM_RIGHT, -12, -17);
    lv_obj_remove_flag(lp, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(lp, LV_OBJ_FLAG_EVENT_BUBBLE);

    lv_obj_t *bar = lv_bar_create(btn);
    lv_obj_set_size(bar, 86, 6);
    lv_bar_set_range(bar, 0, 100);
    lv_bar_set_value(bar, 65, LV_ANIM_OFF);
    lv_obj_remove_flag(bar, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(bar, LV_OBJ_FLAG_EVENT_BUBBLE);
    lv_obj_set_style_bg_color(bar, C_CARD2, LV_PART_MAIN);
    lv_obj_set_style_bg_opa(bar, LV_OPA_COVER, LV_PART_MAIN);
    lv_obj_set_style_radius(bar, 3, LV_PART_MAIN);
    lv_obj_set_style_bg_color(bar, bar_col, LV_PART_INDICATOR);
    lv_obj_set_style_radius(bar, 3, LV_PART_INDICATOR);
    lv_obj_align(bar, LV_ALIGN_BOTTOM_MID, 0, -21);

    *tit_out = t;
    *bar_out = bar;
    return btn;
}

static void build_tile_settings(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t *hdr = lv_label_create(parent);
    lv_obj_set_style_text_font(hdr, fmd(), 0);
    lv_obj_set_style_text_color(hdr, C_WHITE, 0);
    lv_label_set_text(hdr, "设置");
    lv_obj_align(hdr, LV_ALIGN_TOP_MID, 0, 26);

    // Wi-Fi status row (y = 56)
    lv_obj_t *wrow = lv_obj_create(parent);
    lv_obj_set_size(wrow, LV_SIZE_CONTENT, 20);
    lv_obj_set_style_bg_opa(wrow, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(wrow, 0, 0);
    lv_obj_set_style_pad_all(wrow, 0, 0);
    lv_obj_set_flex_flow(wrow, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(wrow, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(wrow, 6, 0);
    lv_obj_align(wrow, LV_ALIGN_TOP_MID, 0, 56);
    lv_obj_remove_flag(wrow, LV_OBJ_FLAG_SCROLLABLE);

    s_cc_wifi_dot = lv_obj_create(wrow);
    lv_obj_set_size(s_cc_wifi_dot, 7, 7);
    lv_obj_set_style_radius(s_cc_wifi_dot, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(s_cc_wifi_dot, C_GREEN, 0);
    lv_obj_set_style_border_width(s_cc_wifi_dot, 0, 0);

    s_cc_wifi_lbl = lv_label_create(wrow);
    lv_obj_set_style_text_font(s_cc_wifi_lbl, fxs(), 0);
    lv_obj_set_style_text_color(s_cc_wifi_lbl, C_TEXT2, 0);
    lv_label_set_text(s_cc_wifi_lbl, "Wi-Fi 连接中...");

    // Subtle separator + Battery indicator (AXP2101)
    lv_obj_t *bsep = lv_obj_create(wrow);
    lv_obj_set_size(bsep, 6, 1);
    lv_obj_set_style_bg_opa(bsep, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(bsep, 0, 0);

    s_cc_bat_ico = lv_label_create(wrow);
    lv_obj_set_style_text_font(s_cc_bat_ico, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_cc_bat_ico, C_GREEN, 0);
    lv_label_set_text(s_cc_bat_ico, LV_SYMBOL_BATTERY_FULL);

    s_cc_bat_lbl = lv_label_create(wrow);
    lv_obj_set_style_text_font(s_cc_bat_lbl, fxs(), 0);
    lv_obj_set_style_text_color(s_cc_bat_lbl, C_TEXT2, 0);
    lv_label_set_text(s_cc_bat_lbl, "--%");

    // Tile 1 (Top-Left, x=-82, y=92): Output Mode (Apple Blue when DLNA, Obsidian when Local)
    s_cc_out = lv_button_create(parent);
    style_flat_btn(s_cc_out, C_CARD, 150, 112, 26);
    lv_obj_align(s_cc_out, LV_ALIGN_TOP_MID, -82, 92);
    lv_obj_set_ext_click_area(s_cc_out, 8);
    lv_obj_add_event_cb(s_cc_out, on_cc_out_toggle, LV_EVENT_CLICKED, NULL);

    s_cc_out_ico = lv_label_create(s_cc_out);
    lv_obj_set_style_text_font(s_cc_out_ico, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(s_cc_out_ico, C_WHITE, 0);
    lv_label_set_text(s_cc_out_ico, LV_SYMBOL_VOLUME_MAX);
    lv_obj_align(s_cc_out_ico, LV_ALIGN_TOP_MID, 0, 14);
    lv_obj_remove_flag(s_cc_out_ico, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(s_cc_out_ico, LV_OBJ_FLAG_EVENT_BUBBLE);

    s_cc_out_tit = lv_label_create(s_cc_out);
    lv_obj_set_style_text_font(s_cc_out_tit, fsm(), 0);
    lv_obj_set_style_text_color(s_cc_out_tit, C_WHITE, 0);
    lv_label_set_text(s_cc_out_tit, "本机播放");
    lv_obj_align(s_cc_out_tit, LV_ALIGN_TOP_MID, 0, 48);
    lv_obj_remove_flag(s_cc_out_tit, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(s_cc_out_tit, LV_OBJ_FLAG_EVENT_BUBBLE);

    s_cc_out_sub = lv_label_create(s_cc_out);
    lv_obj_set_style_text_font(s_cc_out_sub, fxs(), 0);
    lv_obj_set_style_text_color(s_cc_out_sub, C_TEXT2, 0);
    lv_label_set_text(s_cc_out_sub, "板载扬声器");
    lv_obj_align(s_cc_out_sub, LV_ALIGN_BOTTOM_MID, 0, -16);
    lv_obj_remove_flag(s_cc_out_sub, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(s_cc_out_sub, LV_OBJ_FLAG_EVENT_BUBBLE);

    // Tile 2 (Top-Right, x=+82, y=92): Sleep Timer
    s_cc_slp = lv_button_create(parent);
    style_flat_btn(s_cc_slp, C_CARD, 150, 112, 26);
    lv_obj_align(s_cc_slp, LV_ALIGN_TOP_MID, 82, 92);
    lv_obj_add_event_cb(s_cc_slp, on_cc_sleep_cycle, LV_EVENT_CLICKED, NULL);

    lv_obj_t *sic = lv_label_create(s_cc_slp);
    lv_obj_set_style_text_font(sic, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(sic, C_ORANGE, 0);
    lv_label_set_text(sic, LV_SYMBOL_BELL);
    lv_obj_align(sic, LV_ALIGN_TOP_MID, 0, 14);
    lv_obj_remove_flag(sic, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(sic, LV_OBJ_FLAG_EVENT_BUBBLE);

    lv_obj_t *stit = lv_label_create(s_cc_slp);
    lv_obj_set_style_text_font(stit, fsm(), 0);
    lv_obj_set_style_text_color(stit, C_WHITE, 0);
    lv_label_set_text(stit, "睡眠定时");
    lv_obj_align(stit, LV_ALIGN_TOP_MID, 0, 48);
    lv_obj_remove_flag(stit, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(stit, LV_OBJ_FLAG_EVENT_BUBBLE);

    s_cc_slp_sub = lv_label_create(s_cc_slp);
    lv_obj_set_style_text_font(s_cc_slp_sub, fxs(), 0);
    lv_obj_set_style_text_color(s_cc_slp_sub, C_TEXT2, 0);
    lv_label_set_text(s_cc_slp_sub, "已关闭");
    lv_obj_align(s_cc_slp_sub, LV_ALIGN_BOTTOM_MID, 0, -16);
    lv_obj_remove_flag(s_cc_slp_sub, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_flag(s_cc_slp_sub, LV_OBJ_FLAG_EVENT_BUBBLE);

    // Tile 3 & 4 (y = 216): Volume + Brightness with - / + direct adjust
    mk_bar_tile(parent, -82, 216, LV_SYMBOL_VOLUME_MID, "音量 60%", C_ORANGE, &s_cc_vol_tit, &s_cc_vol_bar, on_cc_vol_step);
    mk_bar_tile(parent,  82, 216, LV_SYMBOL_EYE_OPEN,   "亮度 80%", C_BLUE,   &s_cc_brt_tit, &s_cc_brt_bar, on_cc_brt_step);

    // Bottom Reconnect pill (y = 368)
    lv_obj_t *b_re = lv_button_create(parent);
    style_flat_btn(b_re, C_CARD, 150, 38, 19);
    lv_obj_align(b_re, LV_ALIGN_TOP_MID, 0, 368);
    lv_obj_add_event_cb(b_re, on_cc_reconnect, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lre = lv_label_create(b_re);
    lv_obj_set_style_text_font(lre, fxs(), 0);
    lv_obj_set_style_text_color(lre, C_TEXT2, 0);
    lv_label_set_text(lre, "重连设备");
    lv_obj_center(lre);
}

// ── Chapter Picker Overlay ──────────────────────────────────────────────

static void build_chapter_overlay(lv_obj_t *parent) {
    s_chap_ovl = lv_obj_create(parent);
    lv_obj_set_size(s_chap_ovl, 466, 466);
    lv_obj_center(s_chap_ovl);
    lv_obj_set_style_bg_color(s_chap_ovl, C_BG, 0);
    lv_obj_set_style_bg_opa(s_chap_ovl, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(s_chap_ovl, 0, 0);
    lv_obj_remove_flag(s_chap_ovl, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_chap_ovl, LV_OBJ_FLAG_HIDDEN);

    s_chap_title = lv_label_create(s_chap_ovl);
    lv_obj_set_width(s_chap_title, 260);
    lv_obj_set_height(s_chap_title, LV_SIZE_CONTENT);
    lv_label_set_long_mode(s_chap_title, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_style_text_align(s_chap_title, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_chap_title, fmd(), 0);
    lv_obj_set_style_text_color(s_chap_title, C_WHITE, 0);
    lv_label_set_text(s_chap_title, "章节");
    lv_obj_align(s_chap_title, LV_ALIGN_TOP_MID, 0, 30);

    s_chap_list = lv_obj_create(s_chap_ovl);
    lv_obj_set_size(s_chap_list, 340, 290);
    lv_obj_align(s_chap_list, LV_ALIGN_TOP_MID, 0, 68);
    lv_obj_set_scroll_dir(s_chap_list, LV_DIR_VER);
    lv_obj_set_scrollbar_mode(s_chap_list, LV_SCROLLBAR_MODE_OFF);
    lv_obj_set_style_bg_opa(s_chap_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_chap_list, 0, 0);
    lv_obj_set_flex_flow(s_chap_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(s_chap_list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(s_chap_list, 8, 0);
    lv_obj_set_style_pad_top(s_chap_list, 4, 0);
    lv_obj_set_style_pad_bottom(s_chap_list, 44, 0);

    lv_obj_t *b_cls = lv_button_create(s_chap_ovl);
    style_flat_btn(b_cls, C_CARD, 176, 50, 25);
    lv_obj_align(b_cls, LV_ALIGN_BOTTOM_MID, 0, -24);
    lv_obj_set_ext_click_area(b_cls, 12);
    lv_obj_add_event_cb(b_cls, on_close_chapters, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lc = lv_label_create(b_cls);
    lv_obj_set_style_text_font(lc, fmd(), 0);
    lv_obj_set_style_text_color(lc, C_ORANGE, 0);
    lv_label_set_text(lc, "返回");
    lv_obj_center(lc);
}

// ── Screen 05: Side-Button Voice Overlay (Triggered ONLY by GPIO 0) ─────

static void build_voice_overlay(lv_obj_t *parent) {
    s_voice_ovl = lv_obj_create(parent);
    lv_obj_set_size(s_voice_ovl, 466, 466);
    lv_obj_center(s_voice_ovl);
    lv_obj_set_style_bg_color(s_voice_ovl, C_BG, 0);
    lv_obj_set_style_bg_opa(s_voice_ovl, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(s_voice_ovl, 0, 0);
    lv_obj_remove_flag(s_voice_ovl, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_voice_ovl, LV_OBJ_FLAG_HIDDEN);

    // Concentric Apple Watch glowing rings (flat alpha circles — 60fps zero blur cost)
    lv_obj_t *r1 = lv_obj_create(s_voice_ovl);
    lv_obj_set_size(r1, 236, 236);
    lv_obj_align(r1, LV_ALIGN_TOP_MID, 0, 74);
    lv_obj_set_style_radius(r1, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(r1, C_ORANGE, 0);
    lv_obj_set_style_bg_opa(r1, 24, 0);
    lv_obj_set_style_border_width(r1, 0, 0);

    lv_obj_t *r2 = lv_obj_create(s_voice_ovl);
    lv_obj_set_size(r2, 176, 176);
    lv_obj_align(r2, LV_ALIGN_TOP_MID, 0, 104);
    lv_obj_set_style_radius(r2, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(r2, C_ORANGE, 0);
    lv_obj_set_style_bg_opa(r2, 42, 0);
    lv_obj_set_style_border_width(r2, 0, 0);

    lv_obj_t *r3 = lv_obj_create(s_voice_ovl);
    lv_obj_set_size(r3, 118, 118);
    lv_obj_align(r3, LV_ALIGN_TOP_MID, 0, 133);
    lv_obj_set_style_radius(r3, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(r3, C_ORANGE, 0);
    lv_obj_set_style_bg_opa(r3, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(r3, 0, 0);

    lv_obj_t *wave_box = lv_obj_create(r3);
    lv_obj_set_size(wave_box, 80, 68);
    lv_obj_center(wave_box);
    lv_obj_set_style_bg_opa(wave_box, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(wave_box, 0, 0);
    lv_obj_set_style_pad_all(wave_box, 0, 0);
    lv_obj_set_flex_flow(wave_box, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(wave_box, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(wave_box, 7, 0);
    lv_obj_remove_flag(wave_box, LV_OBJ_FLAG_SCROLLABLE);

    static const int init_h[5] = { 16, 28, 42, 28, 16 };
    for (int i = 0; i < 5; i++) {
        s_voice_bars[i] = lv_obj_create(wave_box);
        lv_obj_set_size(s_voice_bars[i], 8, init_h[i]);
        lv_obj_set_style_radius(s_voice_bars[i], 4, 0);
        lv_obj_set_style_bg_color(s_voice_bars[i], C_WHITE, 0);
        lv_obj_set_style_bg_opa(s_voice_bars[i], LV_OPA_COVER, 0);
        lv_obj_set_style_border_width(s_voice_bars[i], 0, 0);
        lv_obj_set_style_pad_all(s_voice_bars[i], 0, 0);
        lv_obj_remove_flag(s_voice_bars[i], LV_OBJ_FLAG_SCROLLABLE);
    }

    s_lbl_voice = lv_label_create(s_voice_ovl);
    lv_obj_set_width(s_lbl_voice, 340);
    lv_label_set_long_mode(s_lbl_voice, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(s_lbl_voice, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_lbl_voice, fmd(), 0);
    lv_obj_set_style_text_color(s_lbl_voice, C_WHITE, 0);
    lv_label_set_text(s_lbl_voice, "正在聆听...");
    lv_obj_align(s_lbl_voice, LV_ALIGN_TOP_MID, 0, 314);

    lv_obj_t *ex1 = lv_label_create(s_voice_ovl);
    lv_obj_set_style_text_font(ex1, fxs(), 0);
    lv_obj_set_style_text_color(ex1, C_ORANGE, 0);
    lv_label_set_text(ex1, "\"播放 樊登的 思考快与慢\"");
    lv_obj_align(ex1, LV_ALIGN_TOP_MID, 0, 350);

    lv_obj_t *ex2 = lv_label_create(s_voice_ovl);
    lv_obj_set_style_text_font(ex2, fxs(), 0);
    lv_obj_set_style_text_color(ex2, C_TEXT2, 0);
    lv_label_set_text(ex2, "\"找一下 李蕾的 书\"");
    lv_obj_align(ex2, LV_ALIGN_TOP_MID, 0, 374);

    lv_obj_t *bdg = lv_obj_create(s_voice_ovl);
    lv_obj_set_size(bdg, 190, 28);
    lv_obj_align(bdg, LV_ALIGN_TOP_MID, 0, 406);
    lv_obj_set_style_bg_color(bdg, C_CARD, 0);
    lv_obj_set_style_bg_opa(bdg, LV_OPA_COVER, 0);
    lv_obj_set_style_radius(bdg, 14, 0);
    lv_obj_set_style_border_width(bdg, 0, 0);
    lv_obj_set_style_pad_all(bdg, 0, 0);
    lv_obj_remove_flag(bdg, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t *bl = lv_label_create(bdg);
    lv_obj_set_style_text_font(bl, fxs(), 0);
    lv_obj_set_style_text_color(bl, C_TEXT2, 0);
    lv_label_set_text(bl, "松开即识别 · 本地 ASR");
    lv_obj_center(bl);
}

static void build_charging_overlay(lv_obj_t *parent) {
    s_chg_ovl = lv_obj_create(parent);
    lv_obj_set_size(s_chg_ovl, 466, 466);
    lv_obj_center(s_chg_ovl);
    lv_obj_set_style_bg_color(s_chg_ovl, C_BG, 0);
    lv_obj_set_style_bg_opa(s_chg_ovl, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(s_chg_ovl, 0, 0);
    lv_obj_set_style_pad_all(s_chg_ovl, 0, 0);
    lv_obj_remove_flag(s_chg_ovl, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_chg_ovl, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_event_cb(s_chg_ovl, on_chg_ovl_wake, LV_EVENT_CLICKED, NULL);
    lv_obj_add_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN);

    // Outer Apple Watch Nightstand green charging ring
    s_chg_arc = lv_arc_create(s_chg_ovl);
    lv_obj_set_size(s_chg_arc, 444, 444);
    lv_obj_center(s_chg_arc);
    lv_arc_set_range(s_chg_arc, 0, 100);
    lv_arc_set_value(s_chg_arc, 0);
    lv_arc_set_bg_angles(s_chg_arc, 0, 360);
    lv_arc_set_rotation(s_chg_arc, 270);
    lv_obj_remove_style(s_chg_arc, NULL, LV_PART_KNOB);
    lv_obj_remove_flag(s_chg_arc, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_set_style_arc_width(s_chg_arc, 10, LV_PART_MAIN);
    lv_obj_set_style_arc_color(s_chg_arc, C_TRACK, LV_PART_MAIN);
    lv_obj_set_style_arc_width(s_chg_arc, 10, LV_PART_INDICATOR);
    lv_obj_set_style_arc_color(s_chg_arc, C_GREEN, LV_PART_INDICATOR);
    lv_obj_set_style_arc_rounded(s_chg_arc, true, LV_PART_INDICATOR);

    lv_obj_t *ico = lv_label_create(s_chg_ovl);
    lv_obj_set_style_text_font(ico, &lv_font_montserrat_28, 0);
    lv_obj_set_style_text_color(ico, C_GREEN, 0);
    lv_label_set_text(ico, LV_SYMBOL_CHARGE);
    lv_obj_align(ico, LV_ALIGN_CENTER, 0, -82);
    lv_obj_remove_flag(ico, LV_OBJ_FLAG_CLICKABLE);

    s_chg_pct = lv_label_create(s_chg_ovl);
    lv_obj_set_style_text_font(s_chg_pct, &lv_font_montserrat_28, 0);
    lv_obj_set_style_text_color(s_chg_pct, C_GREEN, 0);
    lv_obj_set_style_text_letter_space(s_chg_pct, 1, 0);
    lv_obj_set_style_transform_scale(s_chg_pct, 512, 0); // 2.0x -> 56px crisp Nightstand digits
    lv_obj_set_style_transform_pivot_x(s_chg_pct, LV_PCT(50), 0);
    lv_obj_set_style_transform_pivot_y(s_chg_pct, LV_PCT(50), 0);
    lv_label_set_text(s_chg_pct, "--%");
    lv_obj_align(s_chg_pct, LV_ALIGN_CENTER, 0, -4);
    lv_obj_remove_flag(s_chg_pct, LV_OBJ_FLAG_CLICKABLE);

    s_chg_sub = lv_label_create(s_chg_ovl);
    lv_obj_set_style_text_font(s_chg_sub, fsm(), 0);
    lv_obj_set_style_text_color(s_chg_sub, C_TEXT2, 0);
    lv_label_set_text(s_chg_sub, "正在充电");
    lv_obj_align(s_chg_sub, LV_ALIGN_CENTER, 0, 68);
    lv_obj_remove_flag(s_chg_sub, LV_OBJ_FLAG_CLICKABLE);

    lv_obj_t *hint = lv_label_create(s_chg_ovl);
    lv_obj_set_style_text_font(hint, fxs(), 0);
    lv_obj_set_style_text_color(hint, C_TEXT3, 0);
    lv_label_set_text(hint, "轻触屏幕唤醒");
    lv_obj_align(hint, LV_ALIGN_BOTTOM_MID, 0, -48);
    lv_obj_remove_flag(hint, LV_OBJ_FLAG_CLICKABLE);

    // Pure-black screen-off wake shield (absorbs first tap so waking never hits buttons underneath)
    s_sleep_ovl = lv_obj_create(parent);
    lv_obj_set_size(s_sleep_ovl, 466, 466);
    lv_obj_center(s_sleep_ovl);
    lv_obj_set_style_bg_color(s_sleep_ovl, C_BG, 0);
    lv_obj_set_style_bg_opa(s_sleep_ovl, LV_OPA_COVER, 0);
    lv_obj_set_style_border_width(s_sleep_ovl, 0, 0);
    lv_obj_set_style_pad_all(s_sleep_ovl, 0, 0);
    lv_obj_remove_flag(s_sleep_ovl, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_sleep_ovl, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_event_cb(s_sleep_ovl, on_chg_ovl_wake, LV_EVENT_CLICKED, NULL);
    lv_obj_add_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN);
}

// ── Public API ──────────────────────────────────────────────────────────

void ui_round_init(const ui_callbacks_t *cbs, const uint8_t *font_data, size_t font_size) {
    if (cbs) s_cbs = *cbs;

    bsp_display_lock(-1);

    if (font_data && font_size > 0) {
        // Modern Sans-Serif (DengXian / PingFang style), 3 crisp watchOS sizes
        s_font_sm = create_cjk_font(font_data, font_size, 17, 512);
        s_font_xs = s_font_sm;
        s_font_md = create_cjk_font(font_data, font_size, 21, 512);
        s_font_lg = create_cjk_font(font_data, font_size, 28, 256);
        ESP_LOGI(TAG, "Apple Watch Sans-Serif fonts ready (%d bytes, 3 sizes)", (int)font_size);
    }

    s_root = lv_obj_create(NULL);
    lv_obj_set_style_bg_color(s_root, C_BG, 0);
    lv_obj_set_style_bg_opa(s_root, LV_OPA_COVER, 0);
    lv_obj_set_style_text_letter_space(s_root, 2, 0);
    lv_obj_remove_flag(s_root, LV_OBJ_FLAG_SCROLLABLE);

    s_tv = lv_tileview_create(s_root);
    lv_obj_set_size(s_tv, 466, 466);
    lv_obj_center(s_tv);
    lv_obj_set_style_bg_color(s_tv, C_BG, 0);
    lv_obj_set_scrollbar_mode(s_tv, LV_SCROLLBAR_MODE_OFF);
    lv_obj_add_event_cb(s_tv, on_tile_changed, LV_EVENT_VALUE_CHANGED, NULL);

    s_tile[0] = lv_tileview_add_tile(s_tv, 0, 0, LV_DIR_RIGHT);
    s_tile[1] = lv_tileview_add_tile(s_tv, 1, 0, LV_DIR_LEFT | LV_DIR_RIGHT);
    s_tile[2] = lv_tileview_add_tile(s_tv, 2, 0, LV_DIR_LEFT | LV_DIR_RIGHT);
    s_tile[3] = lv_tileview_add_tile(s_tv, 3, 0, LV_DIR_LEFT);

    build_tile_player(s_tile[0]);
    build_tile_shelf(s_tile[1]);
    build_tile_playlists(s_tile[2]);
    build_tile_settings(s_tile[3]);

    // 4-dot page indicator at y = 434 (Figma spec)
    lv_obj_t *dot_bar = lv_obj_create(s_root);
    lv_obj_set_size(dot_bar, LV_SIZE_CONTENT, 10);
    lv_obj_set_style_bg_opa(dot_bar, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(dot_bar, 0, 0);
    lv_obj_set_style_pad_all(dot_bar, 0, 0);
    lv_obj_set_flex_flow(dot_bar, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(dot_bar, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(dot_bar, 8, 0);
    lv_obj_align(dot_bar, LV_ALIGN_BOTTOM_MID, 0, -24);
    lv_obj_remove_flag(dot_bar, LV_OBJ_FLAG_SCROLLABLE);

    for (int i = 0; i < 4; i++) {
        s_dots[i] = lv_obj_create(dot_bar);
        lv_obj_set_style_radius(s_dots[i], 3, 0);
        lv_obj_set_style_border_width(s_dots[i], 0, 0);
        lv_obj_set_style_pad_all(s_dots[i], 0, 0);
    }
    update_page_dots(0);

    build_chapter_overlay(s_root);
    build_voice_overlay(s_root);
    build_charging_overlay(s_root);

    lv_screen_load(s_root);
    lv_timer_create(amoled_idle_timer_cb, 1000, NULL);
    bsp_display_unlock();
}

void ui_round_update_status(const app_status_t *st) {
    if (!st) return;
    bsp_display_lock(-1);

    s_cur_vol = st->volume;
    s_cur_bright = st->brightness;
    s_cur_sleep = st->sleep_minutes;
    s_cur_out = st->output_mode;
    if (st->has_current_book) {
        snprintf(s_cur_book_id, sizeof(s_cur_book_id), "%s", st->current_book.id);
    }

    char top[80];
    if (!st->wifi_connected) {
        snprintf(top, sizeof(top), "连接 Wi-Fi");
        lv_obj_set_style_bg_color(s_dot_out, C_TEXT2, 0);
        lv_obj_set_style_text_color(s_lbl_out, C_TEXT2, 0);
    } else if (!st->logged_in) {
        snprintf(top, sizeof(top), "登录中");
        lv_obj_set_style_bg_color(s_dot_out, C_ORANGE, 0);
        lv_obj_set_style_text_color(s_lbl_out, C_TEXT2, 0);
    } else if (st->output_mode == OUTPUT_DLNA) {
        snprintf(top, sizeof(top), "小爱音箱");
        lv_obj_set_style_bg_color(s_dot_out, C_BLUE, 0);
        lv_obj_set_style_text_color(s_lbl_out, C_TEXT2, 0);
    } else {
        snprintf(top, sizeof(top), "本机");
        lv_obj_set_style_bg_color(s_dot_out, C_GREEN, 0);
        lv_obj_set_style_text_color(s_lbl_out, C_TEXT2, 0);
    }
    if (s_btn_fav && s_lbl_vol_p) {
        lv_obj_set_style_bg_color(s_btn_fav, st->is_favorite ? C_ORANGE_BG : C_CARD, 0);
        lv_obj_set_style_border_color(s_btn_fav, st->is_favorite ? C_ORANGE : C_CARD_RIM, 0);
        lv_label_set_text(s_lbl_vol_p, st->is_favorite ? "已收藏" : "收藏");
        lv_obj_set_style_text_color(s_lbl_vol_p, st->is_favorite ? C_ORANGE : C_WHITE, 0);
    }
    lv_label_set_text(s_lbl_out, top);

    if (st->has_current_book) {
        lv_label_set_text(s_lbl_book, st->current_book.title);
        lv_label_set_text(s_lbl_chap, st->status_text[0] ? st->status_text : st->current_book.last_chapter_title);
    } else {
        lv_label_set_text(s_lbl_book, "橙子听书");
        lv_label_set_text(s_lbl_chap, st->status_text[0] ? st->status_text : "左滑打开书架");
    }

    s_cur_dur_sec = st->dur_sec;
    if (!s_arc_dragging) {
        char t1[16], t2[16], tbuf[44];
        fmt_mmss(st->pos_sec, t1, sizeof(t1));
        fmt_mmss(st->dur_sec, t2, sizeof(t2));
        snprintf(tbuf, sizeof(tbuf), "%s  /  %s", t1, t2);
        lv_label_set_text(s_lbl_time, tbuf);

        int permille = (st->dur_sec > 0) ? (int)((int64_t)st->pos_sec * 1000 / st->dur_sec) : 0;
        if (permille < 0) permille = 0;
        if (permille > 1000) permille = 1000;
        lv_arc_set_value(s_arc_prog, permille);
    }

    s_ui_playing = st->is_playing;
    lv_label_set_text(s_lbl_play, st->is_playing ? LV_SYMBOL_PAUSE : LV_SYMBOL_PLAY);

    // Control Center sync (clean consumer status, no raw IP debug text)
    lv_obj_set_style_bg_color(s_cc_wifi_dot, st->wifi_connected ? C_GREEN : C_TEXT2, 0);
    lv_label_set_text(s_cc_wifi_lbl, st->wifi_connected ? "Wi-Fi 已连接" : "Wi-Fi 连接中...");

    apply_cc_out_visual(st->output_mode == OUTPUT_DLNA);

    if (st->sleep_minutes == 0) {
        lv_label_set_text(s_cc_slp_sub, "已关闭");
        lv_obj_set_style_text_color(s_cc_slp_sub, C_TEXT2, 0);
    } else if (st->sleep_minutes < 0) {
        lv_label_set_text(s_cc_slp_sub, "播完本集");
        lv_obj_set_style_text_color(s_cc_slp_sub, C_ORANGE, 0);
    } else {
        char sb[24];
        snprintf(sb, sizeof(sb), "%d 分钟", st->sleep_minutes);
        lv_label_set_text(s_cc_slp_sub, sb);
        lv_obj_set_style_text_color(s_cc_slp_sub, C_ORANGE, 0);
    }

    char vb[24], bb[24];
    snprintf(vb, sizeof(vb), "音量 %d%%", st->volume);
    lv_label_set_text(s_cc_vol_tit, vb);
    lv_bar_set_value(s_cc_vol_bar, st->volume, LV_ANIM_OFF);

    snprintf(bb, sizeof(bb), "亮度 %d%%", st->brightness);
    lv_label_set_text(s_cc_brt_tit, bb);
    lv_bar_set_value(s_cc_brt_bar, st->brightness, LV_ANIM_OFF);

    bsp_display_unlock();
}

bool ui_round_update_battery(int pct, bool charging) {
    if (!s_cc_bat_ico || !s_cc_bat_lbl) return false;
    if (bsp_display_lock(300) != ESP_OK) return false;
    s_bat_pct = pct;
    s_bat_charging = charging;
    if (pct < 0) {
        lv_label_set_text(s_cc_bat_ico, LV_SYMBOL_BATTERY_EMPTY);
        lv_obj_set_style_text_color(s_cc_bat_ico, C_TEXT2, 0);
        lv_label_set_text(s_cc_bat_lbl, "--%");
        lv_obj_set_style_text_color(s_cc_bat_lbl, C_TEXT2, 0);
    } else {
        if (pct > 100) pct = 100;
        const char *ico = LV_SYMBOL_BATTERY_FULL;
        if (charging)      ico = LV_SYMBOL_CHARGE;
        else if (pct >= 80) ico = LV_SYMBOL_BATTERY_FULL;
        else if (pct >= 55) ico = LV_SYMBOL_BATTERY_3;
        else if (pct >= 30) ico = LV_SYMBOL_BATTERY_2;
        else if (pct >= 15) ico = LV_SYMBOL_BATTERY_1;
        else                ico = LV_SYMBOL_BATTERY_EMPTY;

        lv_color_t col = C_GREEN;
        if (!charging) {
            if (pct < 15)      col = lv_color_hex(0xFF453A);
            else if (pct <= 30) col = C_ORANGE;
        }
        lv_label_set_text(s_cc_bat_ico, ico);
        lv_obj_set_style_text_color(s_cc_bat_ico, col, 0);

        char buf[16];
        snprintf(buf, sizeof(buf), "%d%%", pct);
        lv_label_set_text(s_cc_bat_lbl, buf);
        lv_obj_set_style_text_color(s_cc_bat_lbl, (pct < 15 && !charging) ? col : C_TEXT2, 0);
    }
    refresh_chg_overlay_visuals();
    if (!charging && s_chg_ovl && !lv_obj_has_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN)) {
        lv_obj_add_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN);
        if (s_screen_dimmed) {
            s_screen_dimmed = false;
            bsp_display_brightness_set(s_cur_bright);
        }
    }
    bsp_display_unlock();
    return true;
}

void ui_round_set_cover_image(const uint8_t *img_data, size_t img_len) {
    (void)img_data; (void)img_len;
}

static void add_book_card(lv_obj_t *list, const book_item_t *b, int idx, lv_event_cb_t cb, bool scroll_title) {
    bool is_cur = (s_cur_book_id[0] && strcmp(s_cur_book_id, b->id) == 0);

    // Text-first Apple Watch Obsidian card (322x70, radius 20, hairline rim)
    lv_obj_t *card = lv_button_create(list);
    style_flat_btn(card, is_cur ? C_ORANGE_BG : C_CARD, 322, 70, 20);
    if (is_cur) {
        lv_obj_set_style_border_width(card, 1, 0);
        lv_obj_set_style_border_color(card, C_ORANGE, 0);
    }
    lv_obj_add_event_cb(card, cb, LV_EVENT_CLICKED, (void *)(intptr_t)idx);

    // Subtle 3px warm-orange accent bar ONLY on the currently playing book (saves 52px width!)
    if (is_cur) {
        lv_obj_t *bar = lv_obj_create(card);
        lv_obj_set_size(bar, 3, 30);
        lv_obj_align(bar, LV_ALIGN_LEFT_MID, 12, 0);
        lv_obj_set_style_radius(bar, 2, 0);
        lv_obj_set_style_bg_color(bar, C_ORANGE, 0);
        lv_obj_set_style_bg_opa(bar, LV_OPA_COVER, 0);
        lv_obj_set_style_border_width(bar, 0, 0);
        lv_obj_set_style_pad_all(bar, 0, 0);
        lv_obj_remove_flag(bar, LV_OBJ_FLAG_CLICKABLE);
    }

    int tx = is_cur ? 24 : 18;
    int tw = is_cur ? 280 : 286;
    bool has_sub = (b->last_chapter_title[0] != '\0');
    lv_obj_t *t = lv_label_create(card);
    lv_obj_set_width(t, tw);
    lv_obj_set_height(t, LV_SIZE_CONTENT);
    lv_label_set_long_mode(t, scroll_title ? LV_LABEL_LONG_SCROLL_CIRCULAR : LV_LABEL_LONG_CLIP);
    lv_obj_set_style_text_font(t, fmd(), 0);
    lv_obj_set_style_text_color(t, C_WHITE, 0);
    lv_label_set_text(t, b->title);
    if (has_sub) {
        lv_obj_align(t, LV_ALIGN_TOP_LEFT, tx, 11);

        lv_obj_t *sub = lv_label_create(card);
        lv_obj_set_size(sub, tw, 22);
        lv_label_set_long_mode(sub, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(sub, fxs(), 0);
        lv_obj_set_style_text_color(sub, is_cur ? C_ORANGE : C_TEXT2, 0);
        lv_label_set_text(sub, b->last_chapter_title);
        lv_obj_align(sub, LV_ALIGN_BOTTOM_LEFT, tx, -11);
    } else {
        lv_obj_align(t, LV_ALIGN_LEFT_MID, tx, 0);
    }
}

void ui_round_update_books(const book_item_t *books, int count, shelf_tab_t active_tab) {
    bsp_display_lock(-1);

    s_active_tab = active_tab;
    for (int i = 0; i < 3; i++) {
        bool act = (i == (int)active_tab);
        lv_obj_set_style_bg_color(s_tab_btns[i], act ? C_ORANGE : C_CARD, 0);
        lv_obj_set_style_border_width(s_tab_btns[i], 0, 0);
        lv_obj_t *l = lv_obj_get_child(s_tab_btns[i], 0);
        if (l) lv_obj_set_style_text_color(l, act ? C_WHITE : C_TEXT2, 0);
    }

    lv_obj_clean(s_shelf_list);
    int max_show = 10;
    int limit = count > max_show ? max_show : count;
    if (limit == 0) {
        if (active_tab == SHELF_ALL) {
            lv_obj_t *tip = lv_obj_create(s_shelf_list);
            lv_obj_set_size(tip, 320, 176);
            lv_obj_set_style_bg_color(tip, C_CARD, 0);
            lv_obj_set_style_bg_opa(tip, LV_OPA_COVER, 0);
            lv_obj_set_style_radius(tip, 24, 0);
            lv_obj_set_style_border_width(tip, 0, 0);
            lv_obj_set_style_pad_all(tip, 16, 0);
            lv_obj_remove_flag(tip, LV_OBJ_FLAG_SCROLLABLE);

            lv_obj_t *l1 = lv_label_create(tip);
            lv_obj_set_style_text_font(l1, fmd(), 0);
            lv_obj_set_style_text_color(l1, C_WHITE, 0);
            lv_label_set_text(l1, "按住右侧键语音搜索");
            lv_obj_align(l1, LV_ALIGN_TOP_MID, 0, 10);

            lv_obj_t *l2 = lv_label_create(tip);
            lv_obj_set_style_text_font(l2, fxs(), 0);
            lv_obj_set_style_text_letter_space(l2, 1, 0);
            lv_obj_set_style_text_color(l2, C_ORANGE, 0);
            lv_label_set_text(l2, "\"找一下 樊登的 思考快与慢\"");
            lv_obj_align(l2, LV_ALIGN_CENTER, 0, 10);

            lv_obj_t *l3 = lv_label_create(tip);
            lv_obj_set_style_text_font(l3, fxs(), 0);
            lv_obj_set_style_text_letter_space(l3, 1, 0);
            lv_obj_set_style_text_color(l3, C_TEXT2, 0);
            lv_label_set_text(l3, "\"播放 李蕾的 书\"");
            lv_obj_align(l3, LV_ALIGN_BOTTOM_MID, 0, -10);
        } else {
            lv_obj_t *em = lv_label_create(s_shelf_list);
            lv_obj_set_style_text_font(em, fmd(), 0);
            lv_obj_set_style_text_color(em, C_TEXT2, 0);
            lv_label_set_text(em, "暂无书籍");
        }
    } else {
        for (int i = 0; i < limit; i++) add_book_card(s_shelf_list, &books[i], i, on_book_click, s_active_col == 1);
    }

    bsp_display_unlock();
}

void ui_round_update_playlists(const playlist_item_t *pls, int count) {
    bsp_display_lock(-1);

    s_pl_in_detail = false;
    lv_label_set_text(s_pl_header, "书单");
    char sbuf[32];
    snprintf(sbuf, sizeof(sbuf), "共 %d 个书单", count);
    lv_label_set_text(s_pl_sub, sbuf);
    lv_obj_remove_flag(s_pl_sub, LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_flag(s_pl_back, LV_OBJ_FLAG_HIDDEN);
    lv_obj_clean(s_pl_list);

    int limit = count > 18 ? 18 : count;
    if (limit == 0) {
        lv_obj_t *em = lv_label_create(s_pl_list);
        lv_obj_set_style_text_font(em, fmd(), 0);
        lv_obj_set_style_text_color(em, C_TEXT2, 0);
        lv_label_set_text(em, "暂无书单");
    } else {
        for (int i = 0; i < limit; i++) {
            lv_obj_t *card = lv_button_create(s_pl_list);
            style_flat_btn(card, C_CARD, 326, 78, 24);
            lv_obj_add_event_cb(card, on_pl_click, LV_EVENT_CLICKED, (void *)(intptr_t)i);

            lv_obj_t *t = lv_label_create(card);
            lv_obj_set_width(t, 210);
            lv_label_set_long_mode(t, LV_LABEL_LONG_DOT);
            lv_obj_set_style_text_font(t, fmd(), 0);
            lv_obj_set_style_text_color(t, C_WHITE, 0);
            lv_label_set_text(t, pls[i].title);
            lv_obj_align(t, LV_ALIGN_LEFT_MID, 20, 0);

            // Orange count badge pill (Figma: 66x28, radius 14)
            lv_obj_t *pill = lv_obj_create(card);
            lv_obj_set_size(pill, 66, 28);
            lv_obj_align(pill, LV_ALIGN_RIGHT_MID, -16, 0);
            lv_obj_set_style_bg_color(pill, C_ORANGE_BG, 0);
            lv_obj_set_style_bg_opa(pill, LV_OPA_COVER, 0);
            lv_obj_set_style_radius(pill, 14, 0);
            lv_obj_set_style_border_width(pill, 0, 0);
            lv_obj_set_style_pad_all(pill, 0, 0);
            lv_obj_remove_flag(pill, LV_OBJ_FLAG_CLICKABLE);

            char cbuf[20];
            snprintf(cbuf, sizeof(cbuf), "%d 本", pls[i].book_count);
            lv_obj_t *cnt = lv_label_create(pill);
            lv_obj_set_style_text_font(cnt, fxs(), 0);
            lv_obj_set_style_text_color(cnt, C_ORANGE, 0);
            lv_label_set_text(cnt, cbuf);
            lv_obj_center(cnt);
        }
    }

    bsp_display_unlock();
}

void ui_round_update_playlist_books(const char *pl_title, const book_item_t *books, int count) {
    bsp_display_lock(-1);

    s_pl_in_detail = true;
    lv_label_set_text(s_pl_header, pl_title && pl_title[0] ? pl_title : "书单");
    lv_obj_add_flag(s_pl_sub, LV_OBJ_FLAG_HIDDEN);
    lv_obj_remove_flag(s_pl_back, LV_OBJ_FLAG_HIDDEN);
    lv_obj_clean(s_pl_list);

    int limit = count > 18 ? 18 : count;
    if (limit == 0) {
        lv_obj_t *em = lv_label_create(s_pl_list);
        lv_obj_set_style_text_font(em, fmd(), 0);
        lv_obj_set_style_text_color(em, C_TEXT2, 0);
        lv_label_set_text(em, "书单为空");
    } else {
        for (int i = 0; i < limit; i++) add_book_card(s_pl_list, &books[i], i, on_pl_book_click, s_active_col == 2);
    }

    bsp_display_unlock();
}

void ui_round_update_chapters(const char *book_title, const chapter_item_t *chapters, int count, int active_idx) {
    bsp_display_lock(-1);

    lv_label_set_text(s_chap_title, book_title && book_title[0] ? book_title : "章节");
    lv_obj_clean(s_chap_list);

    int start = active_idx > 5 ? active_idx - 5 : 0;
    int end = start + 35;
    if (end > count) end = count;

    for (int i = start; i < end; i++) {
        bool act = (i == active_idx);
        lv_obj_t *row = lv_button_create(s_chap_list);
        style_flat_btn(row, act ? C_ORANGE_BG : C_CARD, 326, 52, 18);
        if (act) {
            lv_obj_set_style_border_width(row, 1, 0);
            lv_obj_set_style_border_color(row, C_ORANGE, 0);
        }
        lv_obj_set_style_pad_hor(row, 16, 0);
        lv_obj_add_event_cb(row, on_chapter_click, LV_EVENT_CLICKED, (void *)(intptr_t)i);

        lv_obj_t *lbl = lv_label_create(row);
        lv_obj_set_width(lbl, 290);
        lv_label_set_long_mode(lbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(lbl, fsm(), 0);
        lv_obj_set_style_text_color(lbl, act ? C_ORANGE : C_WHITE, 0);
        lv_label_set_text(lbl, chapters[i].title);
        lv_obj_center(lbl);
    }

    bsp_display_unlock();
}

void ui_round_show_player(void) {
    bsp_display_lock(-1);
    lv_tileview_set_tile_by_index(s_tv, 0, 0, LV_ANIM_OFF);
    update_page_dots(0);
    sync_tile_marquee(0);
    bsp_display_unlock();
}

void ui_round_show_shelf(void) {
    bsp_display_lock(-1);
    lv_tileview_set_tile_by_index(s_tv, 1, 0, LV_ANIM_OFF);
    update_page_dots(1);
    sync_tile_marquee(1);
    bsp_display_unlock();
}

void ui_round_go_back(void) {
    bool call_pl_back = false;
    bsp_display_lock(-1);
    if (s_chap_ovl && !lv_obj_has_flag(s_chap_ovl, LV_OBJ_FLAG_HIDDEN)) {
        lv_obj_add_flag(s_chap_ovl, LV_OBJ_FLAG_HIDDEN);
    } else if (s_tv && lv_tileview_get_tile_active(s_tv) == s_tile[2] && s_pl_in_detail) {
        call_pl_back = true;
    } else if (s_tv && lv_tileview_get_tile_active(s_tv) != s_tile[0]) {
        lv_tileview_set_tile_by_index(s_tv, 0, 0, LV_ANIM_OFF);
        update_page_dots(0);
        sync_tile_marquee(0);
    }
    bsp_display_unlock();
    if (call_pl_back && s_cbs.on_back_playlists) {
        s_cbs.on_back_playlists();
    }
}

void ui_round_set_voice_banner(const char *msg) {
    bsp_display_lock(-1);
    if (!msg || !msg[0]) {
        lv_obj_add_flag(s_voice_ovl, LV_OBJ_FLAG_HIDDEN);
    } else {
        lv_label_set_text(s_lbl_voice, msg);
        lv_obj_remove_flag(s_voice_ovl, LV_OBJ_FLAG_HIDDEN);
    }
    bsp_display_unlock();
}

void ui_round_set_voice_level(int level_0_100) {
    static int phase = 0;
    phase++;
    if (level_0_100 < 0) level_0_100 = 0;
    if (level_0_100 > 100) level_0_100 = 100;
    // 5-bar symmetric voice waveform with subtle motion so it visibly dances while speaking
    static const int weights[5] = { 55, 85, 100, 85, 55 };
    bsp_display_lock(-1);
    for (int i = 0; i < 5; i++) {
        if (!s_voice_bars[i]) continue;
        int jitter = ((phase + i * 2) % 3 == 0) ? 6 : -3;
        int h = 10 + (level_0_100 * weights[i] * 54) / 10000 + (level_0_100 > 4 ? jitter : 0);
        if (h < 10) h = 10;
        if (h > 64) h = 64;
        lv_obj_set_height(s_voice_bars[i], h);
    }
    bsp_display_unlock();
}

void ui_round_notify_activity(void) {
    bsp_display_lock(-1);
    lv_display_trigger_activity(NULL);
    if (s_chg_ovl && !lv_obj_has_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN)) {
        lv_obj_add_flag(s_chg_ovl, LV_OBJ_FLAG_HIDDEN);
    }
    if (s_sleep_ovl && !lv_obj_has_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN)) {
        lv_obj_add_flag(s_sleep_ovl, LV_OBJ_FLAG_HIDDEN);
    }
    if (s_screen_dimmed) {
        s_screen_dimmed = false;
        bsp_display_brightness_set(s_cur_bright);
    }
    bsp_display_unlock();
}
