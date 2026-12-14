#include "ui_round.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "lvgl.h"
#include "bsp/esp-bsp.h"
#include "esp_heap_caps.h"
#include "esp_log.h"

static const char *TAG = "ui_round";

// High-contrast AMOLED Watch-OS Palette (zero blur shadows for 60fps smoothness)
#define C_BG        lv_color_hex(0x000000)
#define C_SURFACE   lv_color_hex(0x16161B)
#define C_SURFACE2  lv_color_hex(0x22222A)
#define C_ORANGE    lv_color_hex(0xFF7A00)
#define C_ORANGE_BG lv_color_hex(0x2B1806)
#define C_TEXT      lv_color_hex(0xFFFFFF)
#define C_SUB       lv_color_hex(0x8A8A96)
#define C_GREEN     lv_color_hex(0x30D158)

static ui_callbacks_t s_cbs;

static lv_font_t *s_font_sm = NULL; // 18px
static lv_font_t *s_font_md = NULL; // 22px
static lv_font_t *s_font_lg = NULL; // 28px

// Root + 4-page horizontal swipe tileview
static lv_obj_t *s_root       = NULL;
static lv_obj_t *s_tv         = NULL;
static lv_obj_t *s_tile[4]    = {NULL}; // 0:Player, 1:Shelf, 2:Playlists, 3:Control Center
static lv_obj_t *s_dots[4]    = {NULL};

// Tile 0: Minimalist Watch Dial Player
static lv_obj_t *s_dot_out    = NULL;
static lv_obj_t *s_lbl_out    = NULL;
static lv_obj_t *s_lbl_book   = NULL;
static lv_obj_t *s_lbl_chap   = NULL;
static lv_obj_t *s_lbl_play   = NULL;
static lv_obj_t *s_bar_prog   = NULL;
static lv_obj_t *s_lbl_time   = NULL;
static lv_obj_t *s_voice_ovl  = NULL;
static lv_obj_t *s_lbl_voice  = NULL;
static bool      s_ui_playing = false;

// Tile 1: Bookshelf
static lv_obj_t *s_tab_btns[3] = {NULL};
static lv_obj_t *s_shelf_list  = NULL;
static shelf_tab_t s_active_tab = SHELF_RECENT;

// Tile 2: Playlists
static lv_obj_t *s_pl_header   = NULL;
static lv_obj_t *s_pl_back     = NULL;
static lv_obj_t *s_pl_list     = NULL;

// Tile 3: Watch-OS 2x2 Control Center
static lv_obj_t *s_cc_out      = NULL;
static lv_obj_t *s_cc_out_val  = NULL;
static lv_obj_t *s_cc_slp      = NULL;
static lv_obj_t *s_cc_slp_val  = NULL;
static lv_obj_t *s_cc_vol_val  = NULL;
static lv_obj_t *s_cc_brt_val  = NULL;
static lv_obj_t *s_cc_ip       = NULL;

// Chapter picker overlay
static lv_obj_t *s_chap_ovl    = NULL;
static lv_obj_t *s_chap_title  = NULL;
static lv_obj_t *s_chap_list   = NULL;

static int s_cur_vol = 60;
static int s_cur_bright = 85;
static int s_cur_sleep = 0;
static output_mode_t s_cur_out = OUTPUT_DLNA;

static const lv_font_t *fsm(void) { return s_font_sm ? s_font_sm : &lv_font_montserrat_16; }
static const lv_font_t *fmd(void) { return s_font_md ? s_font_md : &lv_font_montserrat_20; }
static const lv_font_t *flg(void) { return s_font_lg ? s_font_lg : &lv_font_montserrat_24; }

static void fmt_mmss(int sec, char *buf, size_t len) {
    if (sec < 0) sec = 0;
    snprintf(buf, len, "%02d:%02d", sec / 60, sec % 60);
}

static void style_flat_btn(lv_obj_t *btn, lv_color_t bg, int w, int h, int radius) {
    lv_obj_set_size(btn, w, h);
    lv_obj_set_style_bg_color(btn, bg, 0);
    lv_obj_set_style_bg_opa(btn, LV_OPA_COVER, 0);
    lv_obj_set_style_radius(btn, radius, 0);
    lv_obj_set_style_border_width(btn, 0, 0);
    lv_obj_set_style_shadow_width(btn, 0, 0);
    lv_obj_set_style_pad_all(btn, 0, 0);
}

static void update_page_dots(int col) {
    for (int i = 0; i < 4; i++) {
        if (!s_dots[i]) continue;
        bool act = (i == col);
        lv_obj_set_size(s_dots[i], act ? 20 : 6, 6);
        lv_obj_set_style_bg_color(s_dots[i], act ? C_ORANGE : lv_color_hex(0x3A3A44), 0);
    }
}

static void on_tile_changed(lv_event_t *e) {
    lv_obj_t *act = lv_tileview_get_tile_active(s_tv);
    for (int i = 0; i < 4; i++) {
        if (act == s_tile[i]) { update_page_dots(i); break; }
    }
}

// ── Callbacks ───────────────────────────────────────────────────────────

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

static void on_cc_out_toggle(lv_event_t *e) {
    s_cur_out = (s_cur_out == OUTPUT_DLNA) ? OUTPUT_LOCAL : OUTPUT_DLNA;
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
    s_cur_vol += 20;
    if (s_cur_vol > 100) s_cur_vol = 20;
    if (s_cbs.on_set_volume) s_cbs.on_set_volume(s_cur_vol);
}

static void on_cc_brt_step(lv_event_t *e) {
    s_cur_bright += 25;
    if (s_cur_bright > 100) s_cur_bright = 25;
    if (s_cbs.on_set_brightness) s_cbs.on_set_brightness(s_cur_bright);
}

// ── Tile 0: Ultra-Clean Watch-OS Minimalist Player ──────────────────────

static void build_tile_player(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    // Top subtle output indicator
    lv_obj_t *top = lv_obj_create(parent);
    lv_obj_set_size(top, LV_SIZE_CONTENT, 26);
    lv_obj_set_style_bg_opa(top, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(top, 0, 0);
    lv_obj_set_style_pad_all(top, 0, 0);
    lv_obj_set_flex_flow(top, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(top, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(top, 8, 0);
    lv_obj_align(top, LV_ALIGN_TOP_MID, 0, 44);

    s_dot_out = lv_obj_create(top);
    lv_obj_set_size(s_dot_out, 8, 8);
    lv_obj_set_style_radius(s_dot_out, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(s_dot_out, C_ORANGE, 0);
    lv_obj_set_style_border_width(s_dot_out, 0, 0);

    s_lbl_out = lv_label_create(top);
    lv_obj_set_style_text_font(s_lbl_out, fsm(), 0);
    lv_obj_set_style_text_color(s_lbl_out, C_SUB, 0);
    lv_label_set_text(s_lbl_out, "连接中...");

    // Tappable Title + Chapter header block (tap to open Chapter Picker!)
    lv_obj_t *hdr_btn = lv_button_create(parent);
    lv_obj_set_size(hdr_btn, 360, 84);
    lv_obj_set_style_bg_opa(hdr_btn, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(hdr_btn, 0, 0);
    lv_obj_set_style_shadow_width(hdr_btn, 0, 0);
    lv_obj_set_style_pad_all(hdr_btn, 0, 0);
    lv_obj_align(hdr_btn, LV_ALIGN_TOP_MID, 0, 82);
    lv_obj_add_event_cb(hdr_btn, on_open_chapters, LV_EVENT_CLICKED, NULL);

    s_lbl_book = lv_label_create(hdr_btn);
    lv_obj_set_width(s_lbl_book, 350);
    lv_label_set_long_mode(s_lbl_book, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(s_lbl_book, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_lbl_book, flg(), 0);
    lv_obj_set_style_text_color(s_lbl_book, C_TEXT, 0);
    lv_label_set_text(s_lbl_book, "橙子听书");
    lv_obj_align(s_lbl_book, LV_ALIGN_TOP_MID, 0, 2);

    s_lbl_chap = lv_label_create(hdr_btn);
    lv_obj_set_width(s_lbl_chap, 330);
    lv_label_set_long_mode(s_lbl_chap, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(s_lbl_chap, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_lbl_chap, fsm(), 0);
    lv_obj_set_style_text_color(s_lbl_chap, C_SUB, 0);
    lv_label_set_text(s_lbl_chap, "正在加载...");
    lv_obj_align(s_lbl_chap, LV_ALIGN_BOTTOM_MID, 0, -4);

    // Center Hero Transport Row (Big, effortless blind-touch controls)
    lv_obj_t *b_prev = lv_button_create(parent);
    style_flat_btn(b_prev, C_SURFACE, 74, 74, LV_RADIUS_CIRCLE);
    lv_obj_align(b_prev, LV_ALIGN_CENTER, -124, 6);
    lv_obj_add_event_cb(b_prev, on_prev_click, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lp = lv_label_create(b_prev);
    lv_obj_set_style_text_font(lp, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(lp, C_TEXT, 0);
    lv_label_set_text(lp, LV_SYMBOL_PREV);
    lv_obj_center(lp);

    lv_obj_t *b_play = lv_button_create(parent);
    style_flat_btn(b_play, C_ORANGE, 108, 108, LV_RADIUS_CIRCLE);
    lv_obj_align(b_play, LV_ALIGN_CENTER, 0, 6);
    lv_obj_add_event_cb(b_play, on_play_click, LV_EVENT_CLICKED, NULL);
    s_lbl_play = lv_label_create(b_play);
    lv_obj_set_style_text_font(s_lbl_play, &lv_font_montserrat_28, 0);
    lv_obj_set_style_text_color(s_lbl_play, C_BG, 0);
    lv_label_set_text(s_lbl_play, LV_SYMBOL_PLAY);
    lv_obj_center(s_lbl_play);

    lv_obj_t *b_next = lv_button_create(parent);
    style_flat_btn(b_next, C_SURFACE, 74, 74, LV_RADIUS_CIRCLE);
    lv_obj_align(b_next, LV_ALIGN_CENTER, 124, 6);
    lv_obj_add_event_cb(b_next, on_next_click, LV_EVENT_CLICKED, NULL);
    lv_obj_t *ln = lv_label_create(b_next);
    lv_obj_set_style_text_font(ln, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(ln, C_TEXT, 0);
    lv_label_set_text(ln, LV_SYMBOL_NEXT);
    lv_obj_center(ln);

    // Clean sleek horizontal progress bar + time (zero extra screen buttons!)
    s_bar_prog = lv_bar_create(parent);
    lv_obj_set_size(s_bar_prog, 260, 6);
    lv_bar_set_range(s_bar_prog, 0, 100);
    lv_bar_set_value(s_bar_prog, 0, LV_ANIM_OFF);
    lv_obj_set_style_bg_color(s_bar_prog, C_SURFACE2, LV_PART_MAIN);
    lv_obj_set_style_bg_opa(s_bar_prog, LV_OPA_COVER, LV_PART_MAIN);
    lv_obj_set_style_radius(s_bar_prog, 3, LV_PART_MAIN);
    lv_obj_set_style_bg_color(s_bar_prog, C_ORANGE, LV_PART_INDICATOR);
    lv_obj_set_style_radius(s_bar_prog, 3, LV_PART_INDICATOR);
    lv_obj_align(s_bar_prog, LV_ALIGN_BOTTOM_MID, 0, -104);

    s_lbl_time = lv_label_create(parent);
    lv_obj_set_style_text_font(s_lbl_time, &lv_font_montserrat_16, 0);
    lv_obj_set_style_text_color(s_lbl_time, C_SUB, 0);
    lv_label_set_text(s_lbl_time, "00:00 / 00:00");
    lv_obj_align(s_lbl_time, LV_ALIGN_BOTTOM_MID, 0, -72);
}

// ── Tile 1: Clean Bookshelf ─────────────────────────────────────────────

static void build_tile_shelf(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    const char *tabs[3] = { "最近", "全部", "收藏" };
    int xs[3] = { -84, 0, 84 };
    for (int i = 0; i < 3; i++) {
        s_tab_btns[i] = lv_button_create(parent);
        style_flat_btn(s_tab_btns[i], i == 0 ? C_ORANGE : C_SURFACE, 76, 36, LV_RADIUS_CIRCLE);
        lv_obj_align(s_tab_btns[i], LV_ALIGN_TOP_MID, xs[i], 42);
        lv_obj_add_event_cb(s_tab_btns[i], on_tab_click, LV_EVENT_CLICKED, (void *)(intptr_t)i);
        lv_obj_t *l = lv_label_create(s_tab_btns[i]);
        lv_obj_set_style_text_font(l, fsm(), 0);
        lv_obj_set_style_text_color(l, i == 0 ? C_BG : C_SUB, 0);
        lv_label_set_text(l, tabs[i]);
        lv_obj_center(l);
    }

    s_shelf_list = lv_obj_create(parent);
    lv_obj_set_size(s_shelf_list, 356, 332);
    lv_obj_align(s_shelf_list, LV_ALIGN_CENTER, 0, 24);
    lv_obj_set_scroll_dir(s_shelf_list, LV_DIR_VER);
    lv_obj_add_flag(s_shelf_list, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);
    lv_obj_set_style_bg_opa(s_shelf_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_shelf_list, 0, 0);
    lv_obj_set_flex_flow(s_shelf_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(s_shelf_list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(s_shelf_list, 10, 0);
    lv_obj_set_style_pad_top(s_shelf_list, 8, 0);
    lv_obj_set_style_pad_bottom(s_shelf_list, 64, 0);
}

// ── Tile 2: Clean Playlists ─────────────────────────────────────────────

static void build_tile_playlists(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    s_pl_header = lv_label_create(parent);
    lv_obj_set_width(s_pl_header, 220);
    lv_label_set_long_mode(s_pl_header, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(s_pl_header, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_pl_header, fmd(), 0);
    lv_obj_set_style_text_color(s_pl_header, C_ORANGE, 0);
    lv_label_set_text(s_pl_header, "我的书单");
    lv_obj_align(s_pl_header, LV_ALIGN_TOP_MID, 0, 44);

    s_pl_back = lv_button_create(parent);
    style_flat_btn(s_pl_back, C_SURFACE, 66, 34, LV_RADIUS_CIRCLE);
    lv_obj_align(s_pl_back, LV_ALIGN_TOP_MID, -118, 40);
    lv_obj_add_event_cb(s_pl_back, on_pl_back_click, LV_EVENT_CLICKED, NULL);
    lv_obj_add_flag(s_pl_back, LV_OBJ_FLAG_HIDDEN);
    lv_obj_t *lb = lv_label_create(s_pl_back);
    lv_obj_set_style_text_font(lb, fsm(), 0);
    lv_obj_set_style_text_color(lb, C_ORANGE, 0);
    lv_label_set_text(lb, "返回");
    lv_obj_center(lb);

    s_pl_list = lv_obj_create(parent);
    lv_obj_set_size(s_pl_list, 356, 332);
    lv_obj_align(s_pl_list, LV_ALIGN_CENTER, 0, 24);
    lv_obj_set_scroll_dir(s_pl_list, LV_DIR_VER);
    lv_obj_add_flag(s_pl_list, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);
    lv_obj_set_style_bg_opa(s_pl_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_pl_list, 0, 0);
    lv_obj_set_flex_flow(s_pl_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(s_pl_list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(s_pl_list, 10, 0);
    lv_obj_set_style_pad_top(s_pl_list, 8, 0);
    lv_obj_set_style_pad_bottom(s_pl_list, 64, 0);
}

// ── Tile 3: Apple Watch Style 2x2 Control Center Grid ───────────────────

static lv_obj_t *make_cc_tile(lv_obj_t *parent, int x, int y, const char *title, lv_obj_t **val_out, lv_event_cb_t cb) {
    lv_obj_t *btn = lv_button_create(parent);
    style_flat_btn(btn, C_SURFACE, 148, 114, 28);
    lv_obj_align(btn, LV_ALIGN_CENTER, x, y);
    lv_obj_add_event_cb(btn, cb, LV_EVENT_CLICKED, NULL);

    lv_obj_t *t = lv_label_create(btn);
    lv_obj_set_style_text_font(t, fsm(), 0);
    lv_obj_set_style_text_color(t, C_SUB, 0);
    lv_label_set_text(t, title);
    lv_obj_align(t, LV_ALIGN_TOP_MID, 0, 18);

    lv_obj_t *v = lv_label_create(btn);
    lv_obj_set_style_text_font(v, fmd(), 0);
    lv_obj_set_style_text_color(v, C_TEXT, 0);
    lv_label_set_text(v, "--");
    lv_obj_align(v, LV_ALIGN_BOTTOM_MID, 0, -22);
    *val_out = v;
    return btn;
}

static void build_tile_settings(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t *hdr = lv_label_create(parent);
    lv_obj_set_style_text_font(hdr, fmd(), 0);
    lv_obj_set_style_text_color(hdr, C_ORANGE, 0);
    lv_label_set_text(hdr, "控制中心");
    lv_obj_align(hdr, LV_ALIGN_TOP_MID, 0, 44);

    // 2x2 big circular-watch control tiles (zero scrolling needed!)
    s_cc_out = make_cc_tile(parent, -82, -46, "声音输出", &s_cc_out_val, on_cc_out_toggle);
    s_cc_slp = make_cc_tile(parent,  82, -46, "睡眠定时", &s_cc_slp_val, on_cc_sleep_cycle);
    make_cc_tile(parent, -82,  82, "音量调节", &s_cc_vol_val, on_cc_vol_step);
    make_cc_tile(parent,  82,  82, "屏幕亮度", &s_cc_brt_val, on_cc_brt_step);

    s_cc_ip = lv_label_create(parent);
    lv_obj_set_style_text_font(s_cc_ip, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(s_cc_ip, C_SUB, 0);
    lv_label_set_text(s_cc_ip, "IP: ...");
    lv_obj_align(s_cc_ip, LV_ALIGN_BOTTOM_MID, 0, -48);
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
    lv_label_set_long_mode(s_chap_title, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_align(s_chap_title, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_chap_title, fmd(), 0);
    lv_obj_set_style_text_color(s_chap_title, C_ORANGE, 0);
    lv_label_set_text(s_chap_title, "选集");
    lv_obj_align(s_chap_title, LV_ALIGN_TOP_MID, 0, 38);

    s_chap_list = lv_obj_create(s_chap_ovl);
    lv_obj_set_size(s_chap_list, 356, 322);
    lv_obj_align(s_chap_list, LV_ALIGN_CENTER, 0, 12);
    lv_obj_set_scroll_dir(s_chap_list, LV_DIR_VER);
    lv_obj_set_style_bg_opa(s_chap_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_chap_list, 0, 0);
    lv_obj_set_flex_flow(s_chap_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(s_chap_list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(s_chap_list, 8, 0);
    lv_obj_set_style_pad_top(s_chap_list, 8, 0);
    lv_obj_set_style_pad_bottom(s_chap_list, 48, 0);

    lv_obj_t *b_cls = lv_button_create(s_chap_ovl);
    style_flat_btn(b_cls, C_SURFACE, 110, 38, LV_RADIUS_CIRCLE);
    lv_obj_align(b_cls, LV_ALIGN_BOTTOM_MID, 0, -24);
    lv_obj_add_event_cb(b_cls, on_close_chapters, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lc = lv_label_create(b_cls);
    lv_obj_set_style_text_font(lc, fsm(), 0);
    lv_obj_set_style_text_color(lc, C_ORANGE, 0);
    lv_label_set_text(lc, "关闭");
    lv_obj_center(lc);
}

// ── Public API ──────────────────────────────────────────────────────────

void ui_round_init(const ui_callbacks_t *cbs, const uint8_t *font_data, size_t font_size) {
    if (cbs) s_cbs = *cbs;

    bsp_display_lock(-1);

    if (font_data && font_size > 0) {
        // 512-glyph PSRAM cache makes Chinese rendering 10x faster!
        s_font_sm = lv_tiny_ttf_create_data_ex(font_data, font_size, 18, LV_FONT_KERNING_NONE, 512);
        s_font_md = lv_tiny_ttf_create_data_ex(font_data, font_size, 22, LV_FONT_KERNING_NONE, 512);
        s_font_lg = lv_tiny_ttf_create_data_ex(font_data, font_size, 28, LV_FONT_KERNING_NONE, 256);
        ESP_LOGI(TAG, "Cached TinyTTF fonts created (%d bytes)", (int)font_size);
    }

    s_root = lv_obj_create(NULL);
    lv_obj_set_style_bg_color(s_root, C_BG, 0);
    lv_obj_set_style_bg_opa(s_root, LV_OPA_COVER, 0);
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

    // Minimal 4-dot page indicator at bottom
    lv_obj_t *dot_bar = lv_obj_create(s_root);
    lv_obj_set_size(dot_bar, LV_SIZE_CONTENT, 12);
    lv_obj_set_style_bg_opa(dot_bar, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(dot_bar, 0, 0);
    lv_obj_set_style_pad_all(dot_bar, 0, 0);
    lv_obj_set_flex_flow(dot_bar, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(dot_bar, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(dot_bar, 8, 0);
    lv_obj_align(dot_bar, LV_ALIGN_BOTTOM_MID, 0, -20);

    for (int i = 0; i < 4; i++) {
        s_dots[i] = lv_obj_create(dot_bar);
        lv_obj_set_style_radius(s_dots[i], LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_border_width(s_dots[i], 0, 0);
        lv_obj_set_style_pad_all(s_dots[i], 0, 0);
    }
    update_page_dots(0);

    build_chapter_overlay(s_root);

    // Floating voice recognition banner (shown ONLY while physical side button is held)
    s_voice_ovl = lv_obj_create(s_root);
    lv_obj_set_size(s_voice_ovl, 270, 68);
    lv_obj_align(s_voice_ovl, LV_ALIGN_CENTER, 0, 0);
    lv_obj_set_style_bg_color(s_voice_ovl, C_ORANGE, 0);
    lv_obj_set_style_bg_opa(s_voice_ovl, LV_OPA_COVER, 0);
    lv_obj_set_style_radius(s_voice_ovl, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_border_width(s_voice_ovl, 0, 0);
    lv_obj_remove_flag(s_voice_ovl, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_voice_ovl, LV_OBJ_FLAG_HIDDEN);

    s_lbl_voice = lv_label_create(s_voice_ovl);
    lv_obj_set_style_text_font(s_lbl_voice, fmd(), 0);
    lv_obj_set_style_text_color(s_lbl_voice, C_BG, 0);
    lv_label_set_text(s_lbl_voice, "正在聆听...");
    lv_obj_center(s_lbl_voice);

    lv_screen_load(s_root);

    bsp_display_unlock();
}

void ui_round_update_status(const app_status_t *st) {
    if (!st) return;
    bsp_display_lock(-1);

    s_cur_vol = st->volume;
    s_cur_bright = st->brightness;
    s_cur_sleep = st->sleep_minutes;
    s_cur_out = st->output_mode;

    char top[80];
    if (!st->wifi_connected) {
        snprintf(top, sizeof(top), "连接 Wi-Fi...");
        lv_obj_set_style_bg_color(s_dot_out, C_SUB, 0);
    } else if (!st->logged_in) {
        snprintf(top, sizeof(top), "自动登录中...");
        lv_obj_set_style_bg_color(s_dot_out, C_ORANGE, 0);
    } else if (st->output_mode == OUTPUT_DLNA) {
        snprintf(top, sizeof(top), "%s", st->dlna_name[0] ? st->dlna_name : "小爱Play");
        lv_obj_set_style_bg_color(s_dot_out, C_GREEN, 0);
    } else {
        snprintf(top, sizeof(top), "本机喇叭");
        lv_obj_set_style_bg_color(s_dot_out, C_ORANGE, 0);
    }
    lv_label_set_text(s_lbl_out, top);

    if (st->has_current_book) {
        lv_label_set_text(s_lbl_book, st->current_book.title);
        lv_label_set_text(s_lbl_chap, st->status_text[0] ? st->status_text : st->current_book.last_chapter_title);
    } else {
        lv_label_set_text(s_lbl_book, "橙子听书");
        lv_label_set_text(s_lbl_chap, st->status_text[0] ? st->status_text : "左滑打开书架");
    }

    char t1[16], t2[16], tbuf[40];
    fmt_mmss(st->pos_sec, t1, sizeof(t1));
    fmt_mmss(st->dur_sec, t2, sizeof(t2));
    snprintf(tbuf, sizeof(tbuf), "%s / %s", t1, t2);
    lv_label_set_text(s_lbl_time, tbuf);

    int pct = (st->dur_sec > 0) ? (st->pos_sec * 100 / st->dur_sec) : 0;
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    lv_bar_set_value(s_bar_prog, pct, LV_ANIM_OFF);

    s_ui_playing = st->is_playing;
    lv_label_set_text(s_lbl_play, st->is_playing ? LV_SYMBOL_PAUSE : LV_SYMBOL_PLAY);

    // 2x2 Control Center sync
    bool is_dlna = (st->output_mode == OUTPUT_DLNA);
    lv_obj_set_style_bg_color(s_cc_out, is_dlna ? C_ORANGE_BG : C_SURFACE, 0);
    lv_label_set_text(s_cc_out_val, is_dlna ? "小爱音箱" : "本机喇叭");
    lv_obj_set_style_text_color(s_cc_out_val, is_dlna ? C_ORANGE : C_TEXT, 0);

    lv_obj_set_style_bg_color(s_cc_slp, st->sleep_minutes != 0 ? C_ORANGE_BG : C_SURFACE, 0);
    if (st->sleep_minutes == 0) lv_label_set_text(s_cc_slp_val, "已关闭");
    else if (st->sleep_minutes < 0) lv_label_set_text(s_cc_slp_val, "播完本集");
    else {
        char sb[24]; snprintf(sb, sizeof(sb), "%d 分钟", st->sleep_minutes);
        lv_label_set_text(s_cc_slp_val, sb);
    }

    char vb[16], bb[16], ipb[48];
    snprintf(vb, sizeof(vb), "%d%%", st->volume);
    lv_label_set_text(s_cc_vol_val, vb);
    snprintf(bb, sizeof(bb), "%d%%", st->brightness);
    lv_label_set_text(s_cc_brt_val, bb);
    snprintf(ipb, sizeof(ipb), "IP: %s", st->ip_addr[0] ? st->ip_addr : "...");
    lv_label_set_text(s_cc_ip, ipb);

    bsp_display_unlock();
}

void ui_round_set_cover_image(const uint8_t *img_data, size_t img_len) {
    // Minimalist watch dial omits heavy full-size JPEG decode for instant 60fps
    (void)img_data; (void)img_len;
}

static void add_book_card(lv_obj_t *list, const book_item_t *b, int idx, lv_event_cb_t cb) {
    lv_obj_t *card = lv_button_create(list);
    style_flat_btn(card, C_SURFACE, 320, 62, 18);
    lv_obj_set_style_pad_hor(card, 16, 0);
    lv_obj_set_style_pad_ver(card, 8, 0);
    lv_obj_add_event_cb(card, cb, LV_EVENT_CLICKED, (void *)(intptr_t)idx);

    lv_obj_t *t = lv_label_create(card);
    lv_obj_set_width(t, 286);
    lv_label_set_long_mode(t, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(t, fmd(), 0);
    lv_obj_set_style_text_color(t, C_TEXT, 0);
    lv_label_set_text(t, b->title);
    lv_obj_align(t, LV_ALIGN_TOP_LEFT, 0, 0);

    if (b->last_chapter_title[0]) {
        lv_obj_t *sub = lv_label_create(card);
        lv_obj_set_width(sub, 286);
        lv_label_set_long_mode(sub, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(sub, fsm(), 0);
        lv_obj_set_style_text_color(sub, C_SUB, 0);
        lv_label_set_text(sub, b->last_chapter_title);
        lv_obj_align(sub, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    }
}

void ui_round_update_books(const book_item_t *books, int count, shelf_tab_t active_tab) {
    bsp_display_lock(-1);

    s_active_tab = active_tab;
    for (int i = 0; i < 3; i++) {
        bool act = (i == (int)active_tab);
        lv_obj_set_style_bg_color(s_tab_btns[i], act ? C_ORANGE : C_SURFACE, 0);
        lv_obj_t *l = lv_obj_get_child(s_tab_btns[i], 0);
        if (l) lv_obj_set_style_text_color(l, act ? C_BG : C_SUB, 0);
    }

    lv_obj_clean(s_shelf_list);
    int limit = count > 18 ? 18 : count;
    if (limit == 0) {
        lv_obj_t *em = lv_label_create(s_shelf_list);
        lv_obj_set_style_text_font(em, fmd(), 0);
        lv_obj_set_style_text_color(em, C_SUB, 0);
        lv_label_set_text(em, "暂无书籍");
    } else {
        for (int i = 0; i < limit; i++) add_book_card(s_shelf_list, &books[i], i, on_book_click);
    }

    bsp_display_unlock();
}

void ui_round_update_playlists(const playlist_item_t *pls, int count) {
    bsp_display_lock(-1);

    lv_label_set_text(s_pl_header, "我的书单");
    lv_obj_add_flag(s_pl_back, LV_OBJ_FLAG_HIDDEN);
    lv_obj_clean(s_pl_list);

    int limit = count > 18 ? 18 : count;
    if (limit == 0) {
        lv_obj_t *em = lv_label_create(s_pl_list);
        lv_obj_set_style_text_font(em, fmd(), 0);
        lv_obj_set_style_text_color(em, C_SUB, 0);
        lv_label_set_text(em, "暂无书单");
    } else {
        for (int i = 0; i < limit; i++) {
            lv_obj_t *card = lv_button_create(s_pl_list);
            style_flat_btn(card, C_SURFACE, 320, 58, 18);
            lv_obj_set_style_pad_hor(card, 16, 0);
            lv_obj_add_event_cb(card, on_pl_click, LV_EVENT_CLICKED, (void *)(intptr_t)i);

            lv_obj_t *t = lv_label_create(card);
            lv_obj_set_width(t, 210);
            lv_label_set_long_mode(t, LV_LABEL_LONG_DOT);
            lv_obj_set_style_text_font(t, fmd(), 0);
            lv_obj_set_style_text_color(t, C_TEXT, 0);
            lv_label_set_text(t, pls[i].title);
            lv_obj_align(t, LV_ALIGN_LEFT_MID, 0, 0);

            char cbuf[20];
            snprintf(cbuf, sizeof(cbuf), "%d本", pls[i].book_count);
            lv_obj_t *cnt = lv_label_create(card);
            lv_obj_set_style_text_font(cnt, fsm(), 0);
            lv_obj_set_style_text_color(cnt, C_ORANGE, 0);
            lv_label_set_text(cnt, cbuf);
            lv_obj_align(cnt, LV_ALIGN_RIGHT_MID, 0, 0);
        }
    }

    bsp_display_unlock();
}

void ui_round_update_playlist_books(const char *pl_title, const book_item_t *books, int count) {
    bsp_display_lock(-1);

    lv_label_set_text(s_pl_header, pl_title && pl_title[0] ? pl_title : "书单");
    lv_obj_remove_flag(s_pl_back, LV_OBJ_FLAG_HIDDEN);
    lv_obj_clean(s_pl_list);

    int limit = count > 18 ? 18 : count;
    if (limit == 0) {
        lv_obj_t *em = lv_label_create(s_pl_list);
        lv_obj_set_style_text_font(em, fmd(), 0);
        lv_obj_set_style_text_color(em, C_SUB, 0);
        lv_label_set_text(em, "书单为空");
    } else {
        for (int i = 0; i < limit; i++) add_book_card(s_pl_list, &books[i], i, on_pl_book_click);
    }

    bsp_display_unlock();
}

void ui_round_update_chapters(const char *book_title, const chapter_item_t *chapters, int count, int active_idx) {
    bsp_display_lock(-1);

    lv_label_set_text(s_chap_title, book_title && book_title[0] ? book_title : "选集");
    lv_obj_clean(s_chap_list);

    // Show a fast window of up to 35 chapters around active_idx so LVGL stays 60fps
    int start = active_idx > 5 ? active_idx - 5 : 0;
    int end = start + 35;
    if (end > count) end = count;

    for (int i = start; i < end; i++) {
        bool act = (i == active_idx);
        lv_obj_t *row = lv_button_create(s_chap_list);
        style_flat_btn(row, act ? C_ORANGE_BG : C_SURFACE, 320, 50, 16);
        lv_obj_set_style_pad_hor(row, 14, 0);
        lv_obj_add_event_cb(row, on_chapter_click, LV_EVENT_CLICKED, (void *)(intptr_t)i);

        lv_obj_t *lbl = lv_label_create(row);
        lv_obj_set_width(lbl, 290);
        lv_label_set_long_mode(lbl, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(lbl, fsm(), 0);
        lv_obj_set_style_text_color(lbl, act ? C_ORANGE : C_TEXT, 0);
        lv_label_set_text(lbl, chapters[i].title);
        lv_obj_center(lbl);
    }

    bsp_display_unlock();
}

void ui_round_show_player(void) {
    bsp_display_lock(-1);
    lv_tileview_set_tile_by_index(s_tv, 0, 0, LV_ANIM_OFF);
    update_page_dots(0);
    bsp_display_unlock();
}

void ui_round_show_shelf(void) {
    bsp_display_lock(-1);
    lv_tileview_set_tile_by_index(s_tv, 1, 0, LV_ANIM_OFF);
    update_page_dots(1);
    bsp_display_unlock();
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
