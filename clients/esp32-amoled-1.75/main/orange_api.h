#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include "esp_err.h"
#include "app_config.h"

esp_err_t orange_api_login(void);
const char *orange_api_get_token(void);

int orange_api_get_recent(book_item_t *out, int max_count);
int orange_api_get_books(book_item_t *out, int max_count);
int orange_api_search_books(const char *query, book_item_t *out, int max_count);
int orange_api_get_favorites(book_item_t *out, int max_count);
esp_err_t orange_api_set_favorite(const char *book_id, bool favorite);
int orange_api_get_playlists(playlist_item_t *out, int max_count);
int orange_api_get_playlist_books(const char *playlist_id, book_item_t *out, int max_count);
int orange_api_get_chapters(const char *book_id, chapter_item_t *out, int max_count);

bool orange_api_prepare_chapter(const char *chapter_id);
void orange_api_build_stream_url(const char *chapter_id, char *out_url, size_t out_len);
esp_err_t orange_api_report_progress(const char *book_id, const char *chapter_id, int pos_sec, int dur_sec);

// Fetches book cover image (JPEG/PNG) into a newly PSRAM-allocated buffer.
// Caller must free(*out_buf) when done.
esp_err_t orange_api_fetch_cover(const book_item_t *book, uint8_t **out_buf, size_t *out_len);
