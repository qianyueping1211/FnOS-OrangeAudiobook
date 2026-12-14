#pragma once

#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

#define MAX_BOOKS       40
#define MAX_PLAYLISTS   30
#define MAX_CHAPTERS    200
#define MAX_ID_LEN      96
#define MAX_TITLE_LEN   160
#define MAX_URL_LEN     512

typedef enum {
    OUTPUT_DLNA = 0,
    OUTPUT_LOCAL = 1,
} output_mode_t;

typedef enum {
    SHELF_RECENT = 0,
    SHELF_ALL = 1,
    SHELF_FAVORITES = 2,
} shelf_tab_t;

typedef struct {
    char id[MAX_ID_LEN];
    char title[MAX_TITLE_LEN];
    char cover_url[256];
    char library_id[MAX_ID_LEN];
    char last_chapter_id[MAX_ID_LEN];
    char last_chapter_title[MAX_TITLE_LEN];
    int  last_position;
    int  last_duration;
} book_item_t;

typedef struct {
    char id[MAX_ID_LEN];
    char title[MAX_TITLE_LEN];
    int  book_count;
} playlist_item_t;

typedef struct {
    char id[MAX_ID_LEN];
    char title[MAX_TITLE_LEN];
    int  index;
    int  duration;
} chapter_item_t;

typedef struct {
    bool          wifi_connected;
    bool          logged_in;
    char          ip_addr[32];

    output_mode_t output_mode;
    bool          dlna_available;
    char          dlna_name[64];

    bool          is_playing;
    bool          is_loading;
    int           volume;          // 0..100
    int           brightness;      // 10..100
    int           sleep_minutes;   // 0=off, 15, 30, -1=end of chapter
    int64_t       sleep_deadline_ms;

    char          status_text[192];

    book_item_t   current_book;
    bool          has_current_book;
    bool          is_favorite;
    int           current_chapter_idx;
    int           pos_sec;
    int           dur_sec;
} app_status_t;
