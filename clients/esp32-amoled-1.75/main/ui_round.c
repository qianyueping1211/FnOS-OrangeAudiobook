#include "ui_round.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "lvgl.h"
#include "bsp/esp-bsp.h"
#include "esp_heap_caps.h"
#include "esp_log.h"

static const char *TAG = "ui_round";

// Palette: OLED true black + warm amber-orange + dark obsidian cards
#define C_BG        lv_color_hex(0x000000)
#define C_CARD      lv_color_hex(0x141418)
#define C_CARD_HI   lv_color_hex(0x261C10)
#define C_BORDER    lv_color_hex(0x25252E)
#define C_ORANGE    lv_color_hex(0xFF8A00)
#define C_HALO      lv_color_hex(0x331E06)
#define C_TEXT      lv_color_hex(0xFFFFFF)
#define C_SUB       lv_color_hex(0x8E8E9A)
#define C_TRACK     lv_color_hex(0x22222A)
#define C_GREEN     lv_color_hex(0x32D74B)

static ui_callbacks_t s_cbs;

static lv_font_t *s_font_sm = NULL; // 17px
static lv_font_t *s_font_md = NULL; // 21px
static lv_font_t *s_font_lg = NULL; // 26px

// Root screen + 4-tile horizontal swipe tileview
static lv_obj_t *s_root       = NULL;
static lv_obj_t *s_tv         = NULL;
static lv_obj_t *s_tile[4]    = {NULL}; // 0:Player, 1:Shelf, 2:Playlists, 3:Settings
static lv_obj_t *s_dots[4]    = {NULL};

// Tile 0: Immersive Vinyl Player
static lv_obj_t *s_arc_prog   = NULL;
static lv_obj_t *s_dot_out    = NULL;
static lv_obj_t *s_lbl_top    = NULL;
static lv_obj_t *s_cover_img  = NULL;
static lv_obj_t *s_cover_disc = NULL;
static lv_obj_t *s_lbl_book   = NULL;
static lv_obj_t *s_lbl_chap   = NULL;
static lv_obj_t *s_lbl_time   = NULL;
static lv_obj_t *s_lbl_play   = NULL;
static lv_obj_t *s_btn_voice  = NULL;
static bool      s_ui_playing = false;

// Tile 1: Bookshelf
static lv_obj_t *s_tab_btns[3] = {NULL};
static lv_obj_t *s_shelf_list  = NULL;
static shelf_tab_t s_active_tab = SHELF_RECENT;

// Tile 2: Playlists
static lv_obj_t *s_pl_header   = NULL;
static lv_obj_t *s_pl_back     = NULL;
static lv_obj_t *s_pl_list     = NULL;

// Tile 3: Settings
static lv_obj_t *s_btn_dlna    = NULL;
static lv_obj_t *s_btn_local   = NULL;
static lv_obj_t *s_lbl_vol     = NULL;
static lv_obj_t *s_lbl_bright  = NULL;
static lv_obj_t *s_lbl_sleep   = NULL;
static lv_obj_t *s_lbl_net     = NULL;

// Chapter Overlay (opened by tapping cover on Tile 0)
static lv_obj_t *s_chap_ovl    = NULL;
static lv_obj_t *s_chap_title  = NULL;
static lv_obj_t *s_chap_list   = NULL;

static int s_cur_vol = 60;
static int s_cur_bright = 85;
static int s_cur_sleep = 0;

static uint8_t *s_cover_buf = NULL;
static lv_image_dsc_t s_cover_dsc;

static const lv_font_t *fsm(void) { return s_font_sm ? s_font_sm : &lv_font_montserrat_16; }
static const lv_font_t *fmd(void) { return s_font_md ? s_font_md : &lv_font_montserrat_20; }
static const lv_font_t *flg(void) { return s_font_lg ? s_font_lg : &lv_font_montserrat_24; }

static void fmt_mmss(int sec, char *buf, size_t len) {
    if (sec < 0) sec = 0;
    snprintf(buf, len, "%02d:%02d", sec / 60, sec % 60);
}

static void style_pill(lv_obj_t *obj, lv_color_t bg, int w, int h) {
    lv_obj_set_size(obj, w, h);
    lv_obj_set_style_bg_color(obj, bg, 0);
    lv_obj_set_style_bg_opa(obj, LV_OPA_COVER, 0);
    lv_obj_set_style_radius(obj, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_border_width(obj, 0, 0);
    lv_obj_set_style_shadow_width(obj, 0, 0);
    lv_obj_set_style_pad_all(obj, 0, 0);
}

static void update_page_dots(int active_col) {
    for (int i = 0; i < 4; i++) {
        if (!s_dots[i]) continue;
        bool act = (i == active_col);
        lv_obj_set_size(s_dots[i], act ? 18 : 6, 6);
        lv_obj_set_style_bg_color(s_dots[i], act ? C_ORANGE : lv_color_hex(0x3A3A44), 0);
    }
}

static void on_tile_changed(lv_event_t *e) {
    lv_obj_t *act = lv_tileview_get_tile_active(s_tv);
    for (int i = 0; i < 4; i++) {
        if (act == s_tile[i]) {
            update_page_dots(i);
            break;
        }
    }
}

// ── Event Handlers ──────────────────────────────────────────────────────

static void on_play_click(lv_event_t *e) {
    // Instant 0ms visual toggle for responsive feel
    s_ui_playing = !s_ui_playing;
    if (s_lbl_play) lv_label_set_text(s_lbl_play, s_ui_playing ? LV_SYMBOL_PAUSE : LV_SYMBOL_PLAY);
    if (s_cbs.on_toggle_play) s_cbs.on_toggle_play();
}
static void on_prev_click(lv_event_t *e) { if (s_cbs.on_prev_chapter) s_cbs.on_prev_chapter(); }
static void on_next_click(lv_event_t *e) { if (s_cbs.on_next_chapter) s_cbs.on_next_chapter(); }

static void on_voice_pressed(lv_event_t *e) {
    if (s_btn_voice) lv_obj_set_style_bg_color(s_btn_voice, C_ORANGE, 0);
    if (s_lbl_chap) lv_label_set_text(s_lbl_chap, "正在聆听，松开搜索...");
    if (s_cbs.on_voice_start) s_cbs.on_voice_start();
}

static void on_voice_released(lv_event_t *e) {
    if (s_btn_voice) lv_obj_set_style_bg_color(s_btn_voice, C_CARD, 0);
    if (s_lbl_chap) lv_label_set_text(s_lbl_chap, "正在识别语音...");
    if (s_cbs.on_voice_stop) s_cbs.on_voice_stop();
}

static void on_open_chapters(lv_event_t *e) {
    lv_obj_remove_flag(s_chap_ovl, LV_OBJ_FLAG_HIDDEN);
}

static void on_close_chapters(lv_event_t *e) {
    lv_obj_add_flag(s_chap_ovl, LV_OBJ_FLAG_HIDDEN);
}

static void on_chapter_click(lv_event_t *e) {
    int idx = (int)(intptr_t)lv_event_get_user_data(e);
    if (s_cbs.on_select_chapter) s_cbs.on_select_chapter(idx);
    lv_obj_add_flag(s_chap_ovl, LV_OBJ_FLAG_HIDDEN);
}

static void on_tab_click(lv_event_t *e) {
    shelf_tab_t tab = (shelf_tab_t)(intptr_t)lv_event_get_user_data(e);
    s_active_tab = tab;
    if (s_cbs.on_switch_shelf_tab) s_cbs.on_switch_shelf_tab(tab);
}

static void on_book_click(lv_event_t *e) {
    int idx = (int)(intptr_t)lv_event_get_user_data(e);
    if (s_cbs.on_select_book) s_cbs.on_select_book(idx, s_active_tab);
    lv_tileview_set_tile_by_index(s_tv, 0, 0, LV_ANIM_ON);
    update_page_dots(0);
}

static void on_pl_click(lv_event_t *e) {
    int idx = (int)(intptr_t)lv_event_get_user_data(e);
    if (s_cbs.on_select_playlist) s_cbs.on_select_playlist(idx);
}

static void on_pl_book_click(lv_event_t *e) {
    int idx = (int)(intptr_t)lv_event_get_user_data(e);
    if (s_cbs.on_select_playlist_book) s_cbs.on_select_playlist_book(idx);
    lv_tileview_set_tile_by_index(s_tv, 0, 0, LV_ANIM_ON);
    update_page_dots(0);
}

static void on_pl_back_click(lv_event_t *e) {
    if (s_cbs.on_back_playlists) s_cbs.on_back_playlists();
}

static void on_out_dlna(lv_event_t *e)  { if (s_cbs.on_toggle_output) s_cbs.on_toggle_output(OUTPUT_DLNA); }
static void on_out_local(lv_event_t *e) { if (s_cbs.on_toggle_output) s_cbs.on_toggle_output(OUTPUT_LOCAL); }

static void on_vol_delta(lv_event_t *e) {
    s_cur_vol += (int)(intptr_t)lv_event_get_user_data(e);
    if (s_cur_vol < 0) s_cur_vol = 0;
    if (s_cur_vol > 100) s_cur_vol = 100;
    if (s_cbs.on_set_volume) s_cbs.on_set_volume(s_cur_vol);
}

static void on_bright_delta(lv_event_t *e) {
    s_cur_bright += (int)(intptr_t)lv_event_get_user_data(e);
    if (s_cur_bright < 15) s_cur_bright = 15;
    if (s_cur_bright > 100) s_cur_bright = 100;
    if (s_cbs.on_set_brightness) s_cbs.on_set_brightness(s_cur_bright);
}

static void on_sleep_cycle(lv_event_t *e) {
    if (s_cur_sleep == 0) s_cur_sleep = 15;
    else if (s_cur_sleep == 15) s_cur_sleep = 30;
    else if (s_cur_sleep == 30) s_cur_sleep = -1;
    else s_cur_sleep = 0;
    if (s_cbs.on_set_sleep) s_cbs.on_set_sleep(s_cur_sleep);
}

// ── Tile 0: Watch-Grade Circular Vinyl Player ───────────────────────────

static void build_tile_player(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    // Refined 4px outer progress ring (opening at bottom for page dots)
    s_arc_prog = lv_arc_create(parent);
    lv_obj_set_size(s_arc_prog, 456, 456);
    lv_obj_center(s_arc_prog);
    lv_arc_set_rotation(s_arc_prog, 130);
    lv_arc_set_bg_angles(s_arc_prog, 0, 280);
    lv_arc_set_range(s_arc_prog, 0, 100);
    lv_arc_set_value(s_arc_prog, 0);
    lv_obj_set_style_arc_width(s_arc_prog, 5, LV_PART_MAIN);
    lv_obj_set_style_arc_color(s_arc_prog, C_TRACK, LV_PART_MAIN);
    lv_obj_set_style_arc_width(s_arc_prog, 5, LV_PART_INDICATOR);
    lv_obj_set_style_arc_color(s_arc_prog, C_ORANGE, LV_PART_INDICATOR);
    lv_obj_set_style_bg_opa(s_arc_prog, LV_OPA_TRANSP, LV_PART_KNOB);
    lv_obj_set_style_pad_all(s_arc_prog, 0, LV_PART_KNOB);
    // Pure visual progress ring: never hijack horizontal swipe gestures from tileview
    lv_obj_remove_flag(s_arc_prog, LV_OBJ_FLAG_CLICKABLE);

    // Subtle top output status row (breathing dot + clean label)
    lv_obj_t *top_row = lv_obj_create(parent);
    lv_obj_set_size(top_row, LV_SIZE_CONTENT, 26);
    lv_obj_set_style_bg_opa(top_row, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(top_row, 0, 0);
    lv_obj_set_style_pad_all(top_row, 0, 0);
    lv_obj_set_flex_flow(top_row, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(top_row, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(top_row, 8, 0);
    lv_obj_align(top_row, LV_ALIGN_TOP_MID, 0, 30);

    s_dot_out = lv_obj_create(top_row);
    lv_obj_set_size(s_dot_out, 8, 8);
    lv_obj_set_style_radius(s_dot_out, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(s_dot_out, C_ORANGE, 0);
    lv_obj_set_style_border_width(s_dot_out, 0, 0);

    s_lbl_top = lv_label_create(top_row);
    lv_obj_set_style_text_font(s_lbl_top, fsm(), 0);
    lv_obj_set_style_text_color(s_lbl_top, C_SUB, 0);
    lv_label_set_text(s_lbl_top, "连接中...");

    // Outer warm halo ring around the circular vinyl cover (tap cover -> chapters)
    lv_obj_t *halo = lv_button_create(parent);
    lv_obj_set_size(halo, 174, 174);
    lv_obj_align(halo, LV_ALIGN_TOP_MID, 0, 68);
    lv_obj_set_style_radius(halo, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_bg_color(halo, C_HALO, 0);
    lv_obj_set_style_border_color(halo, C_ORANGE, 0);
    lv_obj_set_style_border_width(halo, 2, 0);
    lv_obj_set_style_shadow_width(halo, 24, 0);
    lv_obj_set_style_shadow_color(halo, C_ORANGE, 0);
    lv_obj_set_style_shadow_opa(halo, LV_OPA_30, 0);
    lv_obj_set_style_pad_all(halo, 6, 0);
    lv_obj_add_event_cb(halo, on_open_chapters, LV_EVENT_CLICKED, NULL);

    lv_obj_t *cover_clip = lv_obj_create(halo);
    lv_obj_set_size(cover_clip, 158, 158);
    lv_obj_center(cover_clip);
    lv_obj_set_style_radius(cover_clip, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_clip_corner(cover_clip, true, 0);
    lv_obj_set_style_bg_color(cover_clip, C_CARD, 0);
    lv_obj_set_style_border_width(cover_clip, 0, 0);
    lv_obj_set_style_pad_all(cover_clip, 0, 0);
    lv_obj_remove_flag(cover_clip, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_remove_flag(cover_clip, LV_OBJ_FLAG_CLICKABLE);

    s_cover_disc = lv_label_create(cover_clip);
    lv_obj_set_style_text_font(s_cover_disc, fmd(), 0);
    lv_obj_set_style_text_color(s_cover_disc, C_ORANGE, 0);
    lv_label_set_text(s_cover_disc, "橙子听书");
    lv_obj_center(s_cover_disc);

    s_cover_img = lv_image_create(cover_clip);
    lv_obj_center(s_cover_img);
    lv_obj_add_flag(s_cover_img, LV_OBJ_FLAG_HIDDEN);

    // Ergonomic right-side Press-to-Talk Voice Search button (hold to speak, release to search)
    s_btn_voice = lv_button_create(parent);
    style_pill(s_btn_voice, C_CARD, 52, 52);
    lv_obj_set_style_border_color(s_btn_voice, C_ORANGE, 0);
    lv_obj_set_style_border_width(s_btn_voice, 1, 0);
    lv_obj_align(s_btn_voice, LV_ALIGN_TOP_MID, 134, 129);
    lv_obj_add_event_cb(s_btn_voice, on_voice_pressed, LV_EVENT_PRESSED, NULL);
    lv_obj_add_event_cb(s_btn_voice, on_voice_released, LV_EVENT_RELEASED, NULL);
    lv_obj_add_event_cb(s_btn_voice, on_voice_released, LV_EVENT_PRESS_LOST, NULL);
    lv_obj_t *lv_v = lv_label_create(s_btn_voice);
    lv_obj_set_style_text_font(lv_v, fsm(), 0);
    lv_obj_set_style_text_color(lv_v, C_ORANGE, 0);
    lv_label_set_text(lv_v, "搜");
    lv_obj_center(lv_v);

    // Book title (clean white, centered, marquee)
    s_lbl_book = lv_label_create(parent);
    lv_obj_set_width(s_lbl_book, 336);
    lv_label_set_long_mode(s_lbl_book, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_style_text_align(s_lbl_book, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_lbl_book, flg(), 0);
    lv_obj_set_style_text_color(s_lbl_book, C_TEXT, 0);
    lv_label_set_text(s_lbl_book, "橙子听书");
    lv_obj_align(s_lbl_book, LV_ALIGN_TOP_MID, 0, 254);

    // Chapter title (muted gray)
    s_lbl_chap = lv_label_create(parent);
    lv_obj_set_width(s_lbl_chap, 300);
    lv_label_set_long_mode(s_lbl_chap, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_style_text_align(s_lbl_chap, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_lbl_chap, fsm(), 0);
    lv_obj_set_style_text_color(s_lbl_chap, C_SUB, 0);
    lv_label_set_text(s_lbl_chap, "正在加载...");
    lv_obj_align(s_lbl_chap, LV_ALIGN_TOP_MID, 0, 290);

    // Subtle time label
    s_lbl_time = lv_label_create(parent);
    lv_obj_set_style_text_font(s_lbl_time, &lv_font_montserrat_14, 0);
    lv_obj_set_style_text_color(s_lbl_time, lv_color_hex(0x63636E), 0);
    lv_label_set_text(s_lbl_time, "00:00 / 00:00");
    lv_obj_align(s_lbl_time, LV_ALIGN_TOP_MID, 0, 316);

    // Clean borderless transport row: Prev | Play/Pause | Next
    lv_obj_t *b_prev = lv_button_create(parent);
    lv_obj_set_size(b_prev, 64, 64);
    lv_obj_set_style_bg_opa(b_prev, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(b_prev, 0, 0);
    lv_obj_set_style_shadow_width(b_prev, 0, 0);
    lv_obj_align(b_prev, LV_ALIGN_TOP_MID, -94, 344);
    lv_obj_add_event_cb(b_prev, on_prev_click, LV_EVENT_CLICKED, NULL);
    lv_obj_t *lp = lv_label_create(b_prev);
    lv_obj_set_style_text_font(lp, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(lp, C_TEXT, 0);
    lv_label_set_text(lp, LV_SYMBOL_PREV);
    lv_obj_center(lp);

    lv_obj_t *b_play = lv_button_create(parent);
    style_pill(b_play, C_ORANGE, 74, 74);
    lv_obj_set_style_shadow_width(b_play, 18, 0);
    lv_obj_set_style_shadow_color(b_play, C_ORANGE, 0);
    lv_obj_set_style_shadow_opa(b_play, LV_OPA_40, 0);
    lv_obj_align(b_play, LV_ALIGN_TOP_MID, 0, 339);
    lv_obj_add_event_cb(b_play, on_play_click, LV_EVENT_CLICKED, NULL);
    s_lbl_play = lv_label_create(b_play);
    lv_obj_set_style_text_font(s_lbl_play, &lv_font_montserrat_28, 0);
    lv_obj_set_style_text_color(s_lbl_play, C_BG, 0);
    lv_label_set_text(s_lbl_play, LV_SYMBOL_PLAY);
    lv_obj_center(s_lbl_play);

    lv_obj_t *b_next = lv_button_create(parent);
    lv_obj_set_size(b_next, 64, 64);
    lv_obj_set_style_bg_opa(b_next, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(b_next, 0, 0);
    lv_obj_set_style_shadow_width(b_next, 0, 0);
    lv_obj_align(b_next, LV_ALIGN_TOP_MID, 94, 344);
    lv_obj_add_event_cb(b_next, on_next_click, LV_EVENT_CLICKED, NULL);
    lv_obj_t *ln = lv_label_create(b_next);
    lv_obj_set_style_text_font(ln, &lv_font_montserrat_24, 0);
    lv_obj_set_style_text_color(ln, C_TEXT, 0);
    lv_label_set_text(ln, LV_SYMBOL_NEXT);
    lv_obj_center(ln);
}

// ── Tile 1: Bookshelf (最近 / 全部 / 收藏) ──────────────────────────────

static void build_tile_shelf(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    const char *tabs[3] = { "最近", "全部", "收藏" };
    int xs[3] = { -82, 0, 82 };
    for (int i = 0; i < 3; i++) {
        s_tab_btns[i] = lv_button_create(parent);
        style_pill(s_tab_btns[i], i == 0 ? C_ORANGE : C_CARD, 74, 34);
        lv_obj_align(s_tab_btns[i], LV_ALIGN_TOP_MID, xs[i], 38);
        lv_obj_add_event_cb(s_tab_btns[i], on_tab_click, LV_EVENT_CLICKED, (void *)(intptr_t)i);
        lv_obj_t *l = lv_label_create(s_tab_btns[i]);
        lv_obj_set_style_text_font(l, fsm(), 0);
        lv_obj_set_style_text_color(l, i == 0 ? C_BG : C_SUB, 0);
        lv_label_set_text(l, tabs[i]);
        lv_obj_center(l);
    }

    s_shelf_list = lv_obj_create(parent);
    lv_obj_set_size(s_shelf_list, 360, 340);
    lv_obj_align(s_shelf_list, LV_ALIGN_CENTER, 0, 22);
    lv_obj_set_scroll_dir(s_shelf_list, LV_DIR_VER);
    lv_obj_add_flag(s_shelf_list, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);
    lv_obj_set_style_bg_opa(s_shelf_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_shelf_list, 0, 0);
    lv_obj_set_flex_flow(s_shelf_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(s_shelf_list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(s_shelf_list, 10, 0);
    lv_obj_set_style_pad_top(s_shelf_list, 10, 0);
    lv_obj_set_style_pad_bottom(s_shelf_list, 68, 0);
}

// ── Tile 2: Playlists (书单) ────────────────────────────────────────────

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
    lv_obj_align(s_pl_header, LV_ALIGN_TOP_MID, 0, 40);

    s_pl_back = lv_button_create(parent);
    style_pill(s_pl_back, C_CARD, 66, 32);
    lv_obj_align(s_pl_back, LV_ALIGN_TOP_MID, -118, 38);
    lv_obj_add_event_cb(s_pl_back, on_pl_back_click, LV_EVENT_CLICKED, NULL);
    lv_obj_add_flag(s_pl_back, LV_OBJ_FLAG_HIDDEN);
    lv_obj_t *lb = lv_label_create(s_pl_back);
    lv_obj_set_style_text_font(lb, fsm(), 0);
    lv_obj_set_style_text_color(lb, C_ORANGE, 0);
    lv_label_set_text(lb, "返回");
    lv_obj_center(lb);

    s_pl_list = lv_obj_create(parent);
    lv_obj_set_size(s_pl_list, 360, 340);
    lv_obj_align(s_pl_list, LV_ALIGN_CENTER, 0, 22);
    lv_obj_set_scroll_dir(s_pl_list, LV_DIR_VER);
    lv_obj_add_flag(s_pl_list, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);
    lv_obj_set_style_bg_opa(s_pl_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_pl_list, 0, 0);
    lv_obj_set_flex_flow(s_pl_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(s_pl_list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(s_pl_list, 10, 0);
    lv_obj_set_style_pad_top(s_pl_list, 10, 0);
    lv_obj_set_style_pad_bottom(s_pl_list, 68, 0);
}

// ── Tile 3: Settings & Output Controls (设置) ───────────────────────────

static lv_obj_t *make_setting_card(lv_obj_t *parent, int h) {
    lv_obj_t *c = lv_obj_create(parent);
    lv_obj_set_size(c, 320, h);
    lv_obj_set_style_bg_color(c, C_CARD, 0);
    lv_obj_set_style_radius(c, 20, 0);
    lv_obj_set_style_border_color(c, C_BORDER, 0);
    lv_obj_set_style_border_width(c, 1, 0);
    lv_obj_set_style_pad_hor(c, 14, 0);
    lv_obj_set_style_pad_ver(c, 8, 0);
    lv_obj_remove_flag(c, LV_OBJ_FLAG_SCROLLABLE);
    return c;
}

static void build_tile_settings(lv_obj_t *parent) {
    lv_obj_set_style_bg_color(parent, C_BG, 0);
    lv_obj_set_style_bg_opa(parent, LV_OPA_COVER, 0);
    lv_obj_remove_flag(parent, LV_OBJ_FLAG_SCROLLABLE);

    lv_obj_t *hdr = lv_label_create(parent);
    lv_obj_set_style_text_font(hdr, fmd(), 0);
    lv_obj_set_style_text_color(hdr, C_ORANGE, 0);
    lv_label_set_text(hdr, "播放设置");
    lv_obj_align(hdr, LV_ALIGN_TOP_MID, 0, 38);

    lv_obj_t *list = lv_obj_create(parent);
    lv_obj_set_size(list, 360, 344);
    lv_obj_align(list, LV_ALIGN_CENTER, 0, 22);
    lv_obj_set_scroll_dir(list, LV_DIR_VER);
    lv_obj_add_flag(list, LV_OBJ_FLAG_SCROLL_CHAIN_HOR);
    lv_obj_set_style_bg_opa(list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(list, 0, 0);
    lv_obj_set_flex_flow(list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(list, 10, 0);
    lv_obj_set_style_pad_top(list, 8, 0);
    lv_obj_set_style_pad_bottom(list, 68, 0);

    // Card 1: Output Switch (小爱音箱 vs 本机喇叭)
    lv_obj_t *c_out = make_setting_card(list, 64);
    s_btn_dlna = lv_button_create(c_out);
    style_pill(s_btn_dlna, C_ORANGE, 140, 44);
    lv_obj_align(s_btn_dlna, LV_ALIGN_LEFT_MID, 0, 0);
    lv_obj_add_event_cb(s_btn_dlna, on_out_dlna, LV_EVENT_CLICKED, NULL);
    lv_obj_t *ld = lv_label_create(s_btn_dlna);
    lv_obj_set_style_text_font(ld, fsm(), 0);
    lv_obj_set_style_text_color(ld, C_BG, 0);
    lv_label_set_text(ld, "小爱音箱");
    lv_obj_center(ld);

    s_btn_local = lv_button_create(c_out);
    style_pill(s_btn_local, lv_color_hex(0x22222A), 140, 44);
    lv_obj_align(s_btn_local, LV_ALIGN_RIGHT_MID, 0, 0);
    lv_obj_add_event_cb(s_btn_local, on_out_local, LV_EVENT_CLICKED, NULL);
    lv_obj_t *ll = lv_label_create(s_btn_local);
    lv_obj_set_style_text_font(ll, fsm(), 0);
    lv_obj_set_style_text_color(ll, C_TEXT, 0);
    lv_label_set_text(ll, "本机喇叭");
    lv_obj_center(ll);

    // Card 2: Volume
    lv_obj_t *c_vol = make_setting_card(list, 60);
    lv_obj_t *vm = lv_button_create(c_vol);
    style_pill(vm, lv_color_hex(0x24242E), 46, 42);
    lv_obj_align(vm, LV_ALIGN_LEFT_MID, 0, 0);
    lv_obj_add_event_cb(vm, on_vol_delta, LV_EVENT_CLICKED, (void *)(intptr_t)-10);
    lv_obj_t *lvm = lv_label_create(vm);
    lv_obj_set_style_text_font(lvm, &lv_font_montserrat_24, 0);
    lv_label_set_text(lvm, "-");
    lv_obj_center(lvm);

    s_lbl_vol = lv_label_create(c_vol);
    lv_obj_set_style_text_font(s_lbl_vol, fmd(), 0);
    lv_obj_set_style_text_color(s_lbl_vol, C_TEXT, 0);
    lv_label_set_text(s_lbl_vol, "音量 60%");
    lv_obj_center(s_lbl_vol);

    lv_obj_t *vp = lv_button_create(c_vol);
    style_pill(vp, lv_color_hex(0x24242E), 46, 42);
    lv_obj_align(vp, LV_ALIGN_RIGHT_MID, 0, 0);
    lv_obj_add_event_cb(vp, on_vol_delta, LV_EVENT_CLICKED, (void *)(intptr_t)10);
    lv_obj_t *lvp = lv_label_create(vp);
    lv_obj_set_style_text_font(lvp, &lv_font_montserrat_24, 0);
    lv_label_set_text(lvp, "+");
    lv_obj_center(lvp);

    // Card 3: Brightness
    lv_obj_t *c_br = make_setting_card(list, 60);
    lv_obj_t *bm = lv_button_create(c_br);
    style_pill(bm, lv_color_hex(0x24242E), 46, 42);
    lv_obj_align(bm, LV_ALIGN_LEFT_MID, 0, 0);
    lv_obj_add_event_cb(bm, on_bright_delta, LV_EVENT_CLICKED, (void *)(intptr_t)-15);
    lv_obj_t *lbm = lv_label_create(bm);
    lv_obj_set_style_text_font(lbm, &lv_font_montserrat_24, 0);
    lv_label_set_text(lbm, "-");
    lv_obj_center(lbm);

    s_lbl_bright = lv_label_create(c_br);
    lv_obj_set_style_text_font(s_lbl_bright, fmd(), 0);
    lv_obj_set_style_text_color(s_lbl_bright, C_TEXT, 0);
    lv_label_set_text(s_lbl_bright, "亮度 85%");
    lv_obj_center(s_lbl_bright);

    lv_obj_t *bp = lv_button_create(c_br);
    style_pill(bp, lv_color_hex(0x24242E), 46, 42);
    lv_obj_align(bp, LV_ALIGN_RIGHT_MID, 0, 0);
    lv_obj_add_event_cb(bp, on_bright_delta, LV_EVENT_CLICKED, (void *)(intptr_t)15);
    lv_obj_t *lbp = lv_label_create(bp);
    lv_obj_set_style_text_font(lbp, &lv_font_montserrat_24, 0);
    lv_label_set_text(lbp, "+");
    lv_obj_center(lbp);

    // Card 4: Sleep timer
    lv_obj_t *c_sl = lv_button_create(list);
    lv_obj_set_size(c_sl, 320, 56);
    lv_obj_set_style_bg_color(c_sl, C_CARD, 0);
    lv_obj_set_style_radius(c_sl, 20, 0);
    lv_obj_set_style_border_color(c_sl, C_BORDER, 0);
    lv_obj_set_style_border_width(c_sl, 1, 0);
    lv_obj_add_event_cb(c_sl, on_sleep_cycle, LV_EVENT_CLICKED, NULL);
    s_lbl_sleep = lv_label_create(c_sl);
    lv_obj_set_style_text_font(s_lbl_sleep, fmd(), 0);
    lv_obj_set_style_text_color(s_lbl_sleep, C_TEXT, 0);
    lv_label_set_text(s_lbl_sleep, "睡眠定时: 关");
    lv_obj_center(s_lbl_sleep);

    // Device info footer
    s_lbl_net = lv_label_create(list);
    lv_obj_set_style_text_font(s_lbl_net, fsm(), 0);
    lv_obj_set_style_text_color(s_lbl_net, C_SUB, 0);
    lv_label_set_text(s_lbl_net, "IP: 连接中...");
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
    lv_label_set_long_mode(s_chap_title, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_style_text_align(s_chap_title, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(s_chap_title, fmd(), 0);
    lv_obj_set_style_text_color(s_chap_title, C_ORANGE, 0);
    lv_label_set_text(s_chap_title, "选集");
    lv_obj_align(s_chap_title, LV_ALIGN_TOP_MID, 0, 34);

    s_chap_list = lv_obj_create(s_chap_ovl);
    lv_obj_set_size(s_chap_list, 360, 326);
    lv_obj_align(s_chap_list, LV_ALIGN_CENTER, 0, 10);
    lv_obj_set_style_bg_opa(s_chap_list, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_chap_list, 0, 0);
    lv_obj_set_flex_flow(s_chap_list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(s_chap_list, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_row(s_chap_list, 8, 0);
    lv_obj_set_style_pad_top(s_chap_list, 8, 0);
    lv_obj_set_style_pad_bottom(s_chap_list, 48, 0);

    lv_obj_t *b_cls = lv_button_create(s_chap_ovl);
    style_pill(b_cls, C_CARD, 110, 36);
    lv_obj_align(b_cls, LV_ALIGN_BOTTOM_MID, 0, -22);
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
        s_font_sm = lv_tiny_ttf_create_data(font_data, font_size, 17);
        s_font_md = lv_tiny_ttf_create_data(font_data, font_size, 21);
        s_font_lg = lv_tiny_ttf_create_data(font_data, font_size, 26);
        ESP_LOGI(TAG, "Chinese TinyTTF fonts created (%d bytes)", (int)font_size);
    }

    s_root = lv_obj_create(NULL);
    lv_obj_set_style_bg_color(s_root, C_BG, 0);
    lv_obj_set_style_bg_opa(s_root, LV_OPA_COVER, 0);
    lv_obj_remove_flag(s_root, LV_OBJ_FLAG_SCROLLABLE);

    // 4-page horizontal swipe tileview: 播放 ⇄ 书架 ⇄ 书单 ⇄ 设置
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

    // Minimal 4-dot page indicator at bottom center
    lv_obj_t *dot_bar = lv_obj_create(s_root);
    lv_obj_set_size(dot_bar, LV_SIZE_CONTENT, 12);
    lv_obj_set_style_bg_opa(dot_bar, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(dot_bar, 0, 0);
    lv_obj_set_style_pad_all(dot_bar, 0, 0);
    lv_obj_set_flex_flow(dot_bar, LV_FLEX_FLOW_ROW);
    lv_obj_set_flex_align(dot_bar, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
    lv_obj_set_style_pad_column(dot_bar, 8, 0);
    lv_obj_align(dot_bar, LV_ALIGN_BOTTOM_MID, 0, -22);

    for (int i = 0; i < 4; i++) {
        s_dots[i] = lv_obj_create(dot_bar);
        lv_obj_set_style_radius(s_dots[i], LV_RADIUS_CIRCLE, 0);
        lv_obj_set_style_border_width(s_dots[i], 0, 0);
        lv_obj_set_style_pad_all(s_dots[i], 0, 0);
    }
    update_page_dots(0);

    build_chapter_overlay(s_root);
    lv_screen_load(s_root);

    bsp_display_unlock();
}

void ui_round_update_status(const app_status_t *st) {
    if (!st) return;
    bsp_display_lock(-1);

    s_cur_vol = st->volume;
    s_cur_bright = st->brightness;
    s_cur_sleep = st->sleep_minutes;

    char top[80];
    if (!st->wifi_connected) {
        snprintf(top, sizeof(top), "连接 Wi-Fi...");
        lv_obj_set_style_bg_color(s_dot_out, C_SUB, 0);
    } else if (!st->logged_in) {
        snprintf(top, sizeof(top), "自动登录中...");
        lv_obj_set_style_bg_color(s_dot_out, C_ORANGE, 0);
    } else if (st->output_mode == OUTPUT_DLNA) {
        snprintf(top, sizeof(top), "%s", st->dlna_name[0] ? st->dlna_name : "小爱音箱Play");
        lv_obj_set_style_bg_color(s_dot_out, C_GREEN, 0);
    } else {
        snprintf(top, sizeof(top), "本机喇叭");
        lv_obj_set_style_bg_color(s_dot_out, C_ORANGE, 0);
    }
    lv_label_set_text(s_lbl_top, top);

    if (st->has_current_book) {
        lv_label_set_text(s_lbl_book, st->current_book.title);
        lv_label_set_text(s_lbl_chap, st->status_text[0] ? st->status_text : st->current_book.last_chapter_title);
    } else {
        lv_label_set_text(s_lbl_book, "橙子听书");
        lv_label_set_text(s_lbl_chap, st->status_text[0] ? st->status_text : "右滑打开书架");
    }

    char t1[16], t2[16], tbuf[40];
    fmt_mmss(st->pos_sec, t1, sizeof(t1));
    fmt_mmss(st->dur_sec, t2, sizeof(t2));
    snprintf(tbuf, sizeof(tbuf), "%s / %s", t1, t2);
    lv_label_set_text(s_lbl_time, tbuf);

    int pct = (st->dur_sec > 0) ? (st->pos_sec * 100 / st->dur_sec) : 0;
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    lv_arc_set_value(s_arc_prog, pct);
    s_ui_playing = st->is_playing;
    lv_label_set_text(s_lbl_play, st->is_playing ? LV_SYMBOL_PAUSE : LV_SYMBOL_PLAY);

    // Settings tile sync
    bool is_dlna = (st->output_mode == OUTPUT_DLNA);
    lv_obj_set_style_bg_color(s_btn_dlna, is_dlna ? C_ORANGE : lv_color_hex(0x22222A), 0);
    lv_obj_set_style_bg_color(s_btn_local, !is_dlna ? C_ORANGE : lv_color_hex(0x22222A), 0);
    lv_obj_t *ld = lv_obj_get_child(s_btn_dlna, 0);
    lv_obj_t *ll = lv_obj_get_child(s_btn_local, 0);
    if (ld) lv_obj_set_style_text_color(ld, is_dlna ? C_BG : C_TEXT, 0);
    if (ll) lv_obj_set_style_text_color(ll, !is_dlna ? C_BG : C_TEXT, 0);

    char vbuf[32], bbuf[32], nbuf[96];
    snprintf(vbuf, sizeof(vbuf), "音量 %d%%", st->volume);
    lv_label_set_text(s_lbl_vol, vbuf);
    snprintf(bbuf, sizeof(bbuf), "亮度 %d%%", st->brightness);
    lv_label_set_text(s_lbl_bright, bbuf);

    if (st->sleep_minutes == 0) lv_label_set_text(s_lbl_sleep, "睡眠定时: 关");
    else if (st->sleep_minutes < 0) lv_label_set_text(s_lbl_sleep, "睡眠定时: 播完本集");
    else {
        char sbuf[32];
        snprintf(sbuf, sizeof(sbuf), "睡眠定时: %d分钟", st->sleep_minutes);
        lv_label_set_text(s_lbl_sleep, sbuf);
    }

    snprintf(nbuf, sizeof(nbuf), "IP: %s", st->ip_addr[0] ? st->ip_addr : "未连接");
    lv_label_set_text(s_lbl_net, nbuf);

    bsp_display_unlock();
}

void ui_round_set_cover_image(const uint8_t *img_data, size_t img_len) {
    bsp_display_lock(-1);

    if (s_cover_buf) { free(s_cover_buf); s_cover_buf = NULL; }

    if (!img_data || img_len < 64) {
        lv_obj_add_flag(s_cover_img, LV_OBJ_FLAG_HIDDEN);
        lv_obj_remove_flag(s_cover_disc, LV_OBJ_FLAG_HIDDEN);
        bsp_display_unlock();
        return;
    }

    s_cover_buf = heap_caps_malloc(img_len, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (!s_cover_buf) { bsp_display_unlock(); return; }
    memcpy(s_cover_buf, img_data, img_len);

    memset(&s_cover_dsc, 0, sizeof(s_cover_dsc));
    s_cover_dsc.header.magic = LV_IMAGE_HEADER_MAGIC;
    s_cover_dsc.header.cf = LV_COLOR_FORMAT_RAW;
    s_cover_dsc.data_size = img_len;
    s_cover_dsc.data = s_cover_buf;

    lv_image_set_src(s_cover_img, &s_cover_dsc);
    lv_obj_remove_flag(s_cover_img, LV_OBJ_FLAG_HIDDEN);
    lv_obj_add_flag(s_cover_disc, LV_OBJ_FLAG_HIDDEN);

    bsp_display_unlock();
}

static void add_book_card(lv_obj_t *list, const book_item_t *b, int idx, lv_event_cb_t cb) {
    lv_obj_t *card = lv_button_create(list);
    lv_obj_set_size(card, 324, 66);
    lv_obj_set_style_bg_color(card, C_CARD, 0);
    lv_obj_set_style_radius(card, 18, 0);
    lv_obj_set_style_border_color(card, C_BORDER, 0);
    lv_obj_set_style_border_width(card, 1, 0);
    lv_obj_set_style_pad_left(card, 18, 0);
    lv_obj_set_style_pad_right(card, 14, 0);
    lv_obj_set_style_pad_ver(card, 9, 0);
    lv_obj_add_event_cb(card, cb, LV_EVENT_CLICKED, (void *)(intptr_t)idx);

    // Subtle orange left accent bar
    lv_obj_t *bar = lv_obj_create(card);
    lv_obj_set_size(bar, 4, 34);
    lv_obj_set_style_radius(bar, 2, 0);
    lv_obj_set_style_bg_color(bar, C_ORANGE, 0);
    lv_obj_set_style_border_width(bar, 0, 0);
    lv_obj_align(bar, LV_ALIGN_LEFT_MID, -10, 0);

    lv_obj_t *t = lv_label_create(card);
    lv_obj_set_width(t, 282);
    lv_label_set_long_mode(t, LV_LABEL_LONG_DOT);
    lv_obj_set_style_text_font(t, fmd(), 0);
    lv_obj_set_style_text_color(t, C_TEXT, 0);
    lv_label_set_text(t, b->title);
    lv_obj_align(t, LV_ALIGN_TOP_LEFT, 4, 0);

    if (b->last_chapter_title[0]) {
        lv_obj_t *sub = lv_label_create(card);
        lv_obj_set_width(sub, 282);
        lv_label_set_long_mode(sub, LV_LABEL_LONG_DOT);
        lv_obj_set_style_text_font(sub, fsm(), 0);
        lv_obj_set_style_text_color(sub, C_SUB, 0);
        lv_label_set_text(sub, b->last_chapter_title);
        lv_obj_align(sub, LV_ALIGN_BOTTOM_LEFT, 4, 0);
    }
}

void ui_round_update_books(const book_item_t *books, int count, shelf_tab_t active_tab) {
    bsp_display_lock(-1);

    s_active_tab = active_tab;
    for (int i = 0; i < 3; i++) {
        bool act = (i == (int)active_tab);
        lv_obj_set_style_bg_color(s_tab_btns[i], act ? C_ORANGE : C_CARD, 0);
        lv_obj_t *l = lv_obj_get_child(s_tab_btns[i], 0);
        if (l) lv_obj_set_style_text_color(l, act ? C_BG : C_SUB, 0);
    }

    lv_obj_clean(s_shelf_list);
    if (count == 0) {
        lv_obj_t *em = lv_label_create(s_shelf_list);
        lv_obj_set_style_text_font(em, fmd(), 0);
        lv_obj_set_style_text_color(em, C_SUB, 0);
        lv_label_set_text(em, "暂无书籍");
    } else {
        for (int i = 0; i < count; i++) add_book_card(s_shelf_list, &books[i], i, on_book_click);
    }

    bsp_display_unlock();
}

void ui_round_update_playlists(const playlist_item_t *pls, int count) {
    bsp_display_lock(-1);

    lv_label_set_text(s_pl_header, "我的书单");
    lv_obj_add_flag(s_pl_back, LV_OBJ_FLAG_HIDDEN);
    lv_obj_clean(s_pl_list);

    if (count == 0) {
        lv_obj_t *em = lv_label_create(s_pl_list);
        lv_obj_set_style_text_font(em, fmd(), 0);
        lv_obj_set_style_text_color(em, C_SUB, 0);
        lv_label_set_text(em, "暂无书单");
    } else {
        for (int i = 0; i < count; i++) {
            lv_obj_t *card = lv_button_create(s_pl_list);
            lv_obj_set_size(card, 324, 62);
            lv_obj_set_style_bg_color(card, C_CARD, 0);
            lv_obj_set_style_radius(card, 18, 0);
            lv_obj_set_style_border_color(card, C_BORDER, 0);
            lv_obj_set_style_border_width(card, 1, 0);
            lv_obj_set_style_pad_hor(card, 16, 0);
            lv_obj_add_event_cb(card, on_pl_click, LV_EVENT_CLICKED, (void *)(intptr_t)i);

            lv_obj_t *t = lv_label_create(card);
            lv_obj_set_width(t, 210);
            lv_label_set_long_mode(t, LV_LABEL_LONG_DOT);
            lv_obj_set_style_text_font(t, fmd(), 0);
            lv_obj_set_style_text_color(t, C_TEXT, 0);
            lv_label_set_text(t, pls[i].title);
            lv_obj_align(t, LV_ALIGN_LEFT_MID, 0, 0);

            char cbuf[24];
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

    if (count == 0) {
        lv_obj_t *em = lv_label_create(s_pl_list);
        lv_obj_set_style_text_font(em, fmd(), 0);
        lv_obj_set_style_text_color(em, C_SUB, 0);
        lv_label_set_text(em, "书单为空");
    } else {
        for (int i = 0; i < count; i++) add_book_card(s_pl_list, &books[i], i, on_pl_book_click);
    }

    bsp_display_unlock();
}

void ui_round_update_chapters(const char *book_title, const chapter_item_t *chapters, int count, int active_idx) {
    bsp_display_lock(-1);

    lv_label_set_text(s_chap_title, book_title && book_title[0] ? book_title : "选集");
    lv_obj_clean(s_chap_list);

    for (int i = 0; i < count; i++) {
        bool act = (i == active_idx);
        lv_obj_t *row = lv_button_create(s_chap_list);
        lv_obj_set_size(row, 324, 52);
        lv_obj_set_style_bg_color(row, act ? C_CARD_HI : C_CARD, 0);
        lv_obj_set_style_border_color(row, act ? C_ORANGE : C_BORDER, 0);
        lv_obj_set_style_border_width(row, 1, 0);
        lv_obj_set_style_radius(row, 16, 0);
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
    lv_tileview_set_tile_by_index(s_tv, 0, 0, LV_ANIM_ON);
    update_page_dots(0);
    bsp_display_unlock();
}

void ui_round_show_shelf(void) {
    bsp_display_lock(-1);
    lv_tileview_set_tile_by_index(s_tv, 1, 0, LV_ANIM_ON);
    update_page_dots(1);
    bsp_display_unlock();
}
