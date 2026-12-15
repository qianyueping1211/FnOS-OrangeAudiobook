#include "orange_api.h"
#include "secrets.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "esp_http_client.h"
#include "esp_crt_bundle.h"
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "cJSON.h"

static const char *TAG = "orange_api";
static const char *HTTP_UA = "Mozilla/5.0 (OrangeAudiobook-ESP32)";

static char s_token[512] = "";
static esp_http_client_handle_t s_http = NULL;
static SemaphoreHandle_t s_http_mux = NULL;

typedef struct {
    char  *buf;
    size_t len;
    size_t cap;
} http_buf_t;

static esp_err_t http_event_cb(esp_http_client_event_t *evt) {
    http_buf_t *hb = (http_buf_t *)evt->user_data;
    if (!hb) return ESP_OK;
    if (evt->event_id == HTTP_EVENT_ON_DATA && evt->data_len > 0) {
        if (hb->len + evt->data_len + 1 > hb->cap) {
            size_t new_cap = (hb->cap == 0) ? 16384 : hb->cap * 2;
            while (new_cap < hb->len + evt->data_len + 1) new_cap *= 2;
            if (new_cap > 1024 * 1024) return ESP_ERR_NO_MEM;
            char *nb = heap_caps_realloc(hb->buf, new_cap, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
            if (!nb) return ESP_ERR_NO_MEM;
            hb->buf = nb;
            hb->cap = new_cap;
        }
        memcpy(hb->buf + hb->len, evt->data, evt->data_len);
        hb->len += evt->data_len;
        hb->buf[hb->len] = '\0';
    }
    return ESP_OK;
}

static esp_http_client_handle_t ensure_http_client(const char *url, http_buf_t *out) {
    if (!s_http) {
        esp_http_client_config_t cfg = {
            .url = url,
            .method = HTTP_METHOD_GET,
            .timeout_ms = 6000,
            .buffer_size = 4096,
            .buffer_size_tx = 2048,
            .keep_alive_enable = true,
            .keep_alive_idle = 30,
            .keep_alive_interval = 5,
            .keep_alive_count = 3,
            .user_agent = HTTP_UA,
            .crt_bundle_attach = esp_crt_bundle_attach,
            .event_handler = http_event_cb,
            .user_data = out,
        };
        s_http = esp_http_client_init(&cfg);
    } else {
        esp_http_client_set_url(s_http, url);
        esp_http_client_set_user_data(s_http, out);
    }
    return s_http;
}

static esp_err_t do_request(const char *path, esp_http_client_method_t method,
                            const char *post_body, bool use_auth,
                            http_buf_t *out, int *out_status) {
    if (!s_http_mux) s_http_mux = xSemaphoreCreateMutex();
    xSemaphoreTake(s_http_mux, portMAX_DELAY);

    char url[1400];
    snprintf(url, sizeof(url), "%s%s", APP_SERVER_URL, path);

    esp_err_t err = ESP_FAIL;
    int status = 0;

    memset(out, 0, sizeof(*out));
    for (int attempt = 0; attempt < 2; attempt++) {
        if (attempt > 0) {
            free(out->buf);
            memset(out, 0, sizeof(*out));
        }
        esp_http_client_handle_t client = ensure_http_client(url, out);
        if (!client) {
            err = ESP_FAIL;
            break;
        }
        esp_http_client_set_method(client, method);
        if (use_auth && s_token[0]) {
            char auth[560];
            snprintf(auth, sizeof(auth), "Bearer %s", s_token);
            esp_http_client_set_header(client, "Authorization", auth);
        } else {
            esp_http_client_delete_header(client, "Authorization");
        }
        if (post_body) {
            esp_http_client_set_header(client, "Content-Type", "application/json");
            esp_http_client_set_post_field(client, post_body, strlen(post_body));
        } else {
            esp_http_client_delete_header(client, "Content-Type");
            esp_http_client_set_post_field(client, NULL, 0);
        }

        err = esp_http_client_perform(client);
        status = esp_http_client_get_status_code(client);
        if (err == ESP_OK) break;

        // Stale keep-alive socket: recreate and retry once
        esp_http_client_cleanup(s_http);
        s_http = NULL;
    }

    if (out_status) *out_status = status;
    xSemaphoreGive(s_http_mux);

    if (err != ESP_OK) {
        ESP_LOGE(TAG, "HTTP %s failed: %s", path, esp_err_to_name(err));
        free(out->buf);
        out->buf = NULL;
        out->len = 0;
        return err;
    }
    if (status < 200 || status >= 300) {
        ESP_LOGW(TAG, "HTTP %s status=%d", path, status);
        return ESP_FAIL;
    }
    return ESP_OK;
}

static void url_encode(const char *src, char *dst, size_t dst_len) {
    static const char hex[] = "0123456789ABCDEF";
    size_t j = 0;
    for (size_t i = 0; src[i] && j + 4 < dst_len; i++) {
        unsigned char c = (unsigned char)src[i];
        if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
            (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~') {
            dst[j++] = (char)c;
        } else {
            dst[j++] = '%';
            dst[j++] = hex[c >> 4];
            dst[j++] = hex[c & 0x0F];
        }
    }
    dst[j] = '\0';
}

static void copy_jstr(cJSON *obj, const char *key, char *dst, size_t len) {
    cJSON *v = cJSON_GetObjectItemCaseSensitive(obj, key);
    if (cJSON_IsString(v) && v->valuestring) {
        const unsigned char *s = (const unsigned char *)v->valuestring;
        size_t j = 0;
        while (*s && j + 1 < len) {
            // Replace common Unicode punctuation missing in GB2312/Lite TTF with crisp ASCII equivalents
            if (s[0] == 0xEF && s[1] == 0xBD && s[2] == 0x9C) { // ｜
                dst[j++] = ' '; s += 3;
            } else if (s[0] == 0xE2 && s[1] == 0x80 && (s[2] == 0x9C || s[2] == 0x9D)) { // “ ”
                dst[j++] = '"'; s += 3;
            } else if (s[0] == 0xE2 && s[1] == 0x80 && (s[2] == 0x98 || s[2] == 0x99)) { // ‘ ’
                dst[j++] = '\''; s += 3;
            } else if (s[0] == 0xE2 && s[1] == 0x80 && (s[2] == 0x93 || s[2] == 0x94)) { // – —
                dst[j++] = '-'; s += 3;
            } else if (s[0] == 0xE2 && s[1] == 0x80 && s[2] == 0xA6) { // …
                dst[j++] = '.'; s += 3;
            } else if (s[0] == 0xE3 && s[1] == 0x80 && s[2] == 0x90) { // 【
                dst[j++] = '['; s += 3;
            } else if (s[0] == 0xE3 && s[1] == 0x80 && s[2] == 0x91) { // 】
                dst[j++] = ']'; s += 3;
            } else if (s[0] == 0xE3 && s[1] == 0x80 && (s[2] == 0x8C || s[2] == 0x8D || s[2] == 0x8E || s[2] == 0x8F)) { // 「」『』
                dst[j++] = '"'; s += 3;
            } else if (s[0] == 0xE2 && s[1] == 0x80 && s[2] == 0x8B) { // zero-width space
                s += 3;
            } else if ((s[0] & 0xF8) == 0xF0) { // 4-byte UTF-8 emoji -> skip
                s += (s[1] && s[2] && s[3]) ? 4 : 1;
            } else {
                dst[j++] = (char)*s++;
            }
        }
        dst[j] = '\0';
    }
}

static int copy_jint(cJSON *obj, const char *key, int def) {
    cJSON *v = cJSON_GetObjectItemCaseSensitive(obj, key);
    if (cJSON_IsNumber(v)) return (int)v->valuedouble;
    return def;
}

esp_err_t orange_api_login(void) {
    cJSON *body = cJSON_CreateObject();
    cJSON_AddStringToObject(body, "username", APP_USERNAME);
    cJSON_AddStringToObject(body, "password", APP_PASSWORD);
    char *json_str = cJSON_PrintUnformatted(body);
    cJSON_Delete(body);

    http_buf_t resp;
    int status = 0;
    esp_err_t err = do_request("/api/auth/login", HTTP_METHOD_POST, json_str, false, &resp, &status);
    free(json_str);
    if (err != ESP_OK || !resp.buf) {
        free(resp.buf);
        return ESP_FAIL;
    }

    cJSON *root = cJSON_Parse(resp.buf);
    free(resp.buf);
    if (!root) return ESP_FAIL;

    cJSON *tok = cJSON_GetObjectItemCaseSensitive(root, "token");
    if (cJSON_IsString(tok) && tok->valuestring) {
        strncpy(s_token, tok->valuestring, sizeof(s_token) - 1);
        s_token[sizeof(s_token) - 1] = '\0';
        ESP_LOGI(TAG, "Login OK (token len=%d)", (int)strlen(s_token));
        cJSON_Delete(root);
        return ESP_OK;
    }
    cJSON_Delete(root);
    return ESP_FAIL;
}

const char *orange_api_get_token(void) {
    return s_token;
}

static int parse_books_json(const char *json, book_item_t *out, int max_count, bool is_recent) {
    cJSON *root = cJSON_Parse(json);
    if (!root) return 0;

    cJSON *arr = cJSON_IsArray(root) ? root : cJSON_GetObjectItemCaseSensitive(root, "books");
    if (!cJSON_IsArray(arr) || cJSON_GetArraySize(arr) == 0) {
        cJSON *items = cJSON_GetObjectItemCaseSensitive(root, "items");
        if (cJSON_IsArray(items) && cJSON_GetArraySize(items) > 0) arr = items;
    }
    if (!cJSON_IsArray(arr)) {
        cJSON_Delete(root);
        return 0;
    }

    int count = 0;
    cJSON *it = NULL;
    cJSON_ArrayForEach(it, arr) {
        if (count >= max_count) break;
        book_item_t *b = &out[count];
        memset(b, 0, sizeof(*b));

        if (is_recent) {
            copy_jstr(it, "book_id", b->id, sizeof(b->id));
            copy_jstr(it, "book_title", b->title, sizeof(b->title));
            if (!b->title[0]) copy_jstr(it, "title", b->title, sizeof(b->title));
            copy_jstr(it, "chapter_id", b->last_chapter_id, sizeof(b->last_chapter_id));
            copy_jstr(it, "chapter_title", b->last_chapter_title, sizeof(b->last_chapter_title));
            b->last_position = copy_jint(it, "position", 0);
            b->last_duration = copy_jint(it, "chapter_duration", copy_jint(it, "duration", 0));
        } else {
            copy_jstr(it, "id", b->id, sizeof(b->id));
            copy_jstr(it, "title", b->title, sizeof(b->title));
        }
        copy_jstr(it, "cover_url", b->cover_url, sizeof(b->cover_url));
        copy_jstr(it, "library_id", b->library_id, sizeof(b->library_id));

        if (b->id[0] && b->title[0]) {
            bool dup = false;
            if (is_recent) {
                for (int k = 0; k < count; k++) {
                    if (strcmp(out[k].id, b->id) == 0) {
                        dup = true;
                        break;
                    }
                }
            }
            if (!dup) count++;
        }
    }
    cJSON_Delete(root);
    return count;
}

int orange_api_get_recent(book_item_t *out, int max_count) {
    http_buf_t resp;
    int status = 0;
    if (do_request("/api/progress/recent", HTTP_METHOD_GET, NULL, true, &resp, &status) != ESP_OK || !resp.buf) {
        free(resp.buf);
        return 0;
    }
    int n = parse_books_json(resp.buf, out, max_count, true);
    free(resp.buf);
    ESP_LOGI(TAG, "Recent books: %d", n);
    return n;
}

int orange_api_get_books(book_item_t *out, int max_count) {
    http_buf_t resp;
    int status = 0;
    char path[128];
    int limit = max_count > 24 ? 24 : max_count;
    snprintf(path, sizeof(path), "/api/books/page?page=1&page_size=%d&sort=created", limit);
    if (do_request(path, HTTP_METHOD_GET, NULL, true, &resp, &status) != ESP_OK || !resp.buf) {
        free(resp.buf);
        return 0;
    }
    int n = parse_books_json(resp.buf, out, max_count, false);
    free(resp.buf);
    ESP_LOGI(TAG, "All books (page 1): %d", n);
    return n;
}

int orange_api_search_books(const char *query, book_item_t *out, int max_count) {
    if (!query || !query[0]) return 0;
    char enc[256];
    url_encode(query, enc, sizeof(enc));
    char path[384];
    int limit = max_count > 24 ? 24 : max_count;
    snprintf(path, sizeof(path), "/api/books/page?search=%s&page=1&page_size=%d", enc, limit);
    http_buf_t resp;
    int status = 0;
    if (do_request(path, HTTP_METHOD_GET, NULL, true, &resp, &status) != ESP_OK || !resp.buf) {
        free(resp.buf);
        return 0;
    }
    int n = parse_books_json(resp.buf, out, max_count, false);
    free(resp.buf);
    ESP_LOGI(TAG, "Search '%s' -> %d books", query, n);
    return n;
}

int orange_api_get_favorites(book_item_t *out, int max_count) {
    http_buf_t resp;
    int status = 0;
    if (do_request("/api/favorites", HTTP_METHOD_GET, NULL, true, &resp, &status) != ESP_OK || !resp.buf) {
        free(resp.buf);
        return 0;
    }
    int n = parse_books_json(resp.buf, out, max_count, false);
    free(resp.buf);
    ESP_LOGI(TAG, "Favorites: %d", n);
    return n;
}

esp_err_t orange_api_set_favorite(const char *book_id, bool favorite) {
    if (!book_id || !book_id[0]) return ESP_ERR_INVALID_ARG;
    char path[200];
    snprintf(path, sizeof(path), "/api/favorites/%s", book_id);
    http_buf_t resp;
    int status = 0;
    esp_err_t err = do_request(path, favorite ? HTTP_METHOD_POST : HTTP_METHOD_DELETE,
                               favorite ? "{}" : NULL, true, &resp, &status);
    free(resp.buf);
    ESP_LOGI(TAG, "Favorite %s -> %d (status=%d)", book_id, (int)favorite, status);
    return (err == ESP_OK && status >= 200 && status < 300) ? ESP_OK : ESP_FAIL;
}

int orange_api_get_playlists(playlist_item_t *out, int max_count) {
    http_buf_t resp;
    int status = 0;
    if (do_request("/api/playlists", HTTP_METHOD_GET, NULL, true, &resp, &status) != ESP_OK || !resp.buf) {
        free(resp.buf);
        return 0;
    }
    cJSON *root = cJSON_Parse(resp.buf);
    free(resp.buf);
    if (!root) return 0;

    cJSON *arr = cJSON_IsArray(root) ? root : cJSON_GetObjectItemCaseSensitive(root, "items");
    if (!cJSON_IsArray(arr)) arr = cJSON_GetObjectItemCaseSensitive(root, "playlists");
    if (!cJSON_IsArray(arr)) { cJSON_Delete(root); return 0; }

    int count = 0;
    cJSON *it = NULL;
    cJSON_ArrayForEach(it, arr) {
        if (count >= max_count) break;
        playlist_item_t *pl = &out[count];
        memset(pl, 0, sizeof(*pl));
        copy_jstr(it, "id", pl->id, sizeof(pl->id));
        copy_jstr(it, "title", pl->title, sizeof(pl->title));
        if (!pl->title[0]) copy_jstr(it, "name", pl->title, sizeof(pl->title));
        int cnt = copy_jint(it, "book_count", -1);
        if (cnt < 0) {
            cJSON *b_arr = cJSON_GetObjectItemCaseSensitive(it, "books");
            if (cJSON_IsArray(b_arr)) cnt = cJSON_GetArraySize(b_arr);
            else {
                cJSON *ids = cJSON_GetObjectItemCaseSensitive(it, "book_ids");
                cnt = cJSON_IsArray(ids) ? cJSON_GetArraySize(ids) : 0;
            }
        }
        pl->book_count = cnt;
        if (pl->id[0] && pl->title[0]) count++;
    }
    cJSON_Delete(root);
    ESP_LOGI(TAG, "Playlists: %d", count);
    return count;
}

int orange_api_get_playlist_books(const char *playlist_id, book_item_t *out, int max_count) {
    char path[256];
    snprintf(path, sizeof(path), "/api/playlists/%s", playlist_id);
    http_buf_t resp;
    int status = 0;
    if (do_request(path, HTTP_METHOD_GET, NULL, true, &resp, &status) != ESP_OK || !resp.buf) {
        free(resp.buf);
        return 0;
    }
    int n = parse_books_json(resp.buf, out, max_count, false);
    free(resp.buf);
    ESP_LOGI(TAG, "Playlist %s books: %d", playlist_id, n);
    return n;
}

int orange_api_get_chapters(const char *book_id, chapter_item_t *out, int max_count) {
    char path[256];
    snprintf(path, sizeof(path), "/api/books/%s/chapters", book_id);
    http_buf_t resp;
    int status = 0;
    if (do_request(path, HTTP_METHOD_GET, NULL, true, &resp, &status) != ESP_OK || !resp.buf) {
        free(resp.buf);
        return 0;
    }

    cJSON *root = cJSON_Parse(resp.buf);
    free(resp.buf);
    if (!root) return 0;

    cJSON *arr = cJSON_IsArray(root) ? root : cJSON_GetObjectItemCaseSensitive(root, "items");
    if (!cJSON_IsArray(arr)) {
        arr = cJSON_GetObjectItemCaseSensitive(root, "chapters");
    }
    if (!cJSON_IsArray(arr)) {
        cJSON_Delete(root);
        return 0;
    }

    int count = 0;
    cJSON *it = NULL;
    cJSON_ArrayForEach(it, arr) {
        if (count >= max_count) break;
        chapter_item_t *c = &out[count];
        memset(c, 0, sizeof(*c));
        copy_jstr(it, "id", c->id, sizeof(c->id));
        copy_jstr(it, "title", c->title, sizeof(c->title));
        c->index = copy_jint(it, "chapter_index", count + 1);
        c->duration = copy_jint(it, "duration", 0);
        if (c->id[0]) {
            if (!c->title[0]) snprintf(c->title, sizeof(c->title), "第 %d 集", c->index);
            count++;
        }
    }
    cJSON_Delete(root);
    ESP_LOGI(TAG, "Chapters for %s: %d", book_id, count);
    return count;
}

bool orange_api_prepare_chapter(const char *chapter_id) {
    if (!chapter_id || strncmp(chapter_id, "source-", 7) != 0) {
        return true;
    }
    char path[1024];
    snprintf(path, sizeof(path), "/api/stream/%s?prepare=true&token=%s", chapter_id, s_token);
    for (int i = 0; i < 4; i++) {
        http_buf_t resp;
        int status = 0;
        esp_err_t err = do_request(path, HTTP_METHOD_GET, NULL, true, &resp, &status);
        free(resp.buf);
        if (err == ESP_OK && status == 200) return true;
        vTaskDelay(pdMS_TO_TICKS(600));
    }
    return false;
}

void orange_api_build_stream_url(const char *chapter_id, char *out_url, size_t out_len) {
    snprintf(out_url, out_len, "%s/api/stream/%s?token=%s", APP_SERVER_URL, chapter_id, s_token);
}

esp_err_t orange_api_report_progress(const char *book_id, const char *chapter_id, int pos_sec, int dur_sec) {
    if (!book_id || !book_id[0] || !chapter_id || !chapter_id[0]) return ESP_ERR_INVALID_ARG;
    cJSON *body = cJSON_CreateObject();
    cJSON_AddStringToObject(body, "book_id", book_id);
    cJSON_AddStringToObject(body, "chapter_id", chapter_id);
    cJSON_AddNumberToObject(body, "position", pos_sec);
    if (dur_sec > 0) cJSON_AddNumberToObject(body, "duration", dur_sec);
    char *json_str = cJSON_PrintUnformatted(body);
    cJSON_Delete(body);

    http_buf_t resp;
    int status = 0;
    esp_err_t err = do_request("/api/progress", HTTP_METHOD_POST, json_str, true, &resp, &status);
    free(json_str);
    free(resp.buf);
    return err;
}

esp_err_t orange_api_fetch_cover(const book_item_t *book, uint8_t **out_buf, size_t *out_len) {
    *out_buf = NULL;
    *out_len = 0;
    if (!book || !book->cover_url[0]) return ESP_ERR_NOT_FOUND;

    char path[1200];
    if (strncmp(book->cover_url, "/api/", 5) == 0) {
        const char *sep = strchr(book->cover_url, '?') ? "&" : "?";
        snprintf(path, sizeof(path), "%s%sw=200&token=%s", book->cover_url, sep, s_token);
    } else {
        char enc_path[320];
        url_encode(book->cover_url, enc_path, sizeof(enc_path));
        snprintf(path, sizeof(path), "/api/proxy/cover?path=%s&book_id=%s&library_id=%s&w=200&token=%s",
                 enc_path, book->id, book->library_id, s_token);
    }

    http_buf_t resp;
    int status = 0;
    esp_err_t err = do_request(path, HTTP_METHOD_GET, NULL, true, &resp, &status);
    if (err != ESP_OK || !resp.buf || resp.len < 64) {
        free(resp.buf);
        return ESP_FAIL;
    }
    *out_buf = (uint8_t *)resp.buf;
    *out_len = resp.len;
    ESP_LOGI(TAG, "Cover fetched: %d bytes", (int)resp.len);
    return ESP_OK;
}
