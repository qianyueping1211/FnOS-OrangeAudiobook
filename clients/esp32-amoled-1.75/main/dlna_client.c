#include "dlna_client.h"
#include "secrets.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "esp_http_client.h"
#include "esp_log.h"
#include "lwip/sockets.h"
#include "lwip/inet.h"

static const char *TAG = "dlna_cli";

static char s_avt_url[256] = "";
static char s_rc_url[256] = "";
static char s_dev_name[64] = APP_DLNA_DEFAULT_NAME;
static bool s_available = false;

typedef struct {
    char  *buf;
    size_t len;
    size_t cap;
} soap_buf_t;

static esp_err_t soap_http_cb(esp_http_client_event_t *evt) {
    soap_buf_t *sb = (soap_buf_t *)evt->user_data;
    if (!sb) return ESP_OK;
    if (evt->event_id == HTTP_EVENT_ON_DATA && evt->data_len > 0) {
        size_t copy = evt->data_len;
        if (sb->len + copy >= sb->cap) copy = sb->cap - sb->len - 1;
        if (copy > 0) {
            memcpy(sb->buf + sb->len, evt->data, copy);
            sb->len += copy;
            sb->buf[sb->len] = '\0';
        }
    }
    return ESP_OK;
}

static void xml_escape(const char *src, char *dst, size_t dst_len) {
    size_t j = 0;
    for (size_t i = 0; src[i] && j + 6 < dst_len; i++) {
        switch (src[i]) {
            case '&':  memcpy(dst + j, "&amp;", 5);  j += 5; break;
            case '<':  memcpy(dst + j, "&lt;", 4);   j += 4; break;
            case '>':  memcpy(dst + j, "&gt;", 4);   j += 4; break;
            case '"':  memcpy(dst + j, "&quot;", 6); j += 6; break;
            case '\'': memcpy(dst + j, "&apos;", 6); j += 6; break;
            default:   dst[j++] = src[i]; break;
        }
    }
    dst[j] = '\0';
}

static bool extract_xml_tag(const char *xml, const char *tag, char *out, size_t out_len) {
    char open_tag[64], close_tag[64];
    snprintf(open_tag, sizeof(open_tag), "<%s>", tag);
    snprintf(close_tag, sizeof(close_tag), "</%s>", tag);
    const char *s = strstr(xml, open_tag);
    if (!s) return false;
    s += strlen(open_tag);
    const char *e = strstr(s, close_tag);
    if (!e) return false;
    size_t n = (size_t)(e - s);
    if (n >= out_len) n = out_len - 1;
    memcpy(out, s, n);
    out[n] = '\0';
    return true;
}

static int parse_hms(const char *hms) {
    int h = 0, m = 0, s = 0;
    if (sscanf(hms, "%d:%d:%d", &h, &m, &s) == 3) {
        return h * 3600 + m * 60 + s;
    }
    return 0;
}

static esp_err_t soap_request(const char *url, const char *service, const char *action,
                              const char *body_xml, char *resp_buf, size_t resp_cap) {
    if (!url || !url[0]) return ESP_ERR_INVALID_STATE;

    char *envelope = malloc(4608);
    if (!envelope) return ESP_ERR_NO_MEM;
    snprintf(envelope, 4608,
        "<?xml version=\"1.0\" encoding=\"utf-8\"?>"
        "<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" "
        "s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\">"
        "<s:Body>%s</s:Body></s:Envelope>",
        body_xml);

    char soap_action[160];
    snprintf(soap_action, sizeof(soap_action), "\"urn:schemas-upnp-org:service:%s:1#%s\"", service, action);

    soap_buf_t sb = { .buf = resp_buf, .len = 0, .cap = resp_cap };
    if (resp_buf && resp_cap > 0) resp_buf[0] = '\0';

    esp_http_client_config_t cfg = {
        .url = url,
        .method = HTTP_METHOD_POST,
        .timeout_ms = 6000,
        .event_handler = soap_http_cb,
        .user_data = resp_buf ? &sb : NULL,
    };
    esp_http_client_handle_t cli = esp_http_client_init(&cfg);
    if (!cli) { free(envelope); return ESP_FAIL; }

    esp_http_client_set_header(cli, "Content-Type", "text/xml; charset=\"utf-8\"");
    esp_http_client_set_header(cli, "SOAPAction", soap_action);
    esp_http_client_set_post_field(cli, envelope, strlen(envelope));

    esp_err_t err = esp_http_client_perform(cli);
    int status = esp_http_client_get_status_code(cli);
    esp_http_client_cleanup(cli);
    free(envelope);

    if (err != ESP_OK || status < 200 || status >= 300) {
        ESP_LOGW(TAG, "SOAP %s#%s failed: err=%d status=%d", service, action, err, status);
        return ESP_FAIL;
    }
    return ESP_OK;
}

void dlna_init(void) {
    if (APP_DLNA_AVT_URL[0]) {
        strncpy(s_avt_url, APP_DLNA_AVT_URL, sizeof(s_avt_url) - 1);
        strncpy(s_rc_url, APP_DLNA_RC_URL, sizeof(s_rc_url) - 1);
        s_available = true;
        ESP_LOGI(TAG, "Default DLNA configured: %s", s_dev_name);
    }
}

bool dlna_discover(int timeout_ms) {
    int sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (sock < 0) return s_available;

    struct timeval tv = { .tv_sec = timeout_ms / 1000, .tv_usec = (timeout_ms % 1000) * 1000 };
    setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));

    struct sockaddr_in dst = {0};
    dst.sin_family = AF_INET;
    dst.sin_port = htons(1900);
    inet_aton("239.255.255.250", &dst.sin_addr);

    const char *msearch =
        "M-SEARCH * HTTP/1.1\r\n"
        "HOST: 239.255.255.250:1900\r\n"
        "MAN: \"ssdp:discover\"\r\n"
        "MX: 2\r\n"
        "ST: urn:schemas-upnp-org:service:AVTransport:1\r\n\r\n";

    sendto(sock, msearch, strlen(msearch), 0, (struct sockaddr *)&dst, sizeof(dst));

    char rx[1024];
    int n = recv(sock, rx, sizeof(rx) - 1, 0);
    close(sock);

    if (n <= 0) {
        ESP_LOGI(TAG, "SSDP timeout, using fallback=%d", s_available);
        return s_available;
    }
    rx[n] = '\0';

    char *loc = strcasestr(rx, "LOCATION:");
    if (!loc) return s_available;
    loc += 9;
    while (*loc == ' ' || *loc == '\t') loc++;
    char *eol = strpbrk(loc, "\r\n");
    if (eol) *eol = '\0';

    ESP_LOGI(TAG, "SSDP found LOCATION: %s", loc);

    // Fetch device.xml to parse friendlyName and controlURLs
    char *xml = malloc(4096);
    if (!xml) return s_available;
    soap_buf_t sb = { .buf = xml, .len = 0, .cap = 4096 };
    xml[0] = '\0';

    esp_http_client_config_t cfg = {
        .url = loc,
        .timeout_ms = 4000,
        .event_handler = soap_http_cb,
        .user_data = &sb,
    };
    esp_http_client_handle_t cli = esp_http_client_init(&cfg);
    if (cli && esp_http_client_perform(cli) == ESP_OK && esp_http_client_get_status_code(cli) == 200) {
        char base[128] = "";
        const char *scheme_end = strstr(loc, "://");
        if (scheme_end) {
            const char *path_start = strchr(scheme_end + 3, '/');
            size_t blen = path_start ? (size_t)(path_start - loc) : strlen(loc);
            if (blen < sizeof(base)) {
                memcpy(base, loc, blen);
                base[blen] = '\0';
            }
        }
        char fname[64];
        if (extract_xml_tag(xml, "friendlyName", fname, sizeof(fname))) {
            snprintf(s_dev_name, sizeof(s_dev_name), "%s", fname);
        }
        const char *avt_sec = strstr(xml, "AVTransport:1");
        if (avt_sec) {
            char ctrl[160];
            if (extract_xml_tag(avt_sec, "controlURL", ctrl, sizeof(ctrl))) {
                snprintf(s_avt_url, sizeof(s_avt_url), "%s%s", (ctrl[0] == '/') ? base : "", ctrl);
                s_available = true;
            }
        }
        const char *rc_sec = strstr(xml, "RenderingControl:1");
        if (rc_sec) {
            char ctrl[160];
            if (extract_xml_tag(rc_sec, "controlURL", ctrl, sizeof(ctrl))) {
                snprintf(s_rc_url, sizeof(s_rc_url), "%s%s", (ctrl[0] == '/') ? base : "", ctrl);
            }
        }
        ESP_LOGI(TAG, "DLNA Ready: %s -> %s", s_dev_name, s_avt_url);
    }
    if (cli) esp_http_client_cleanup(cli);
    free(xml);
    return s_available;
}

bool dlna_is_available(void) { return s_available; }
const char *dlna_get_device_name(void) { return s_dev_name; }

esp_err_t dlna_play_url(const char *audio_url, const char *title) {
    char *esc_url = malloc(1024);
    char *esc_title = malloc(256);
    char *didl = malloc(1600);
    char *esc_didl = malloc(2400);
    char *body = malloc(3600);
    if (!esc_url || !esc_title || !didl || !esc_didl || !body) {
        free(esc_url); free(esc_title); free(didl); free(esc_didl); free(body);
        return ESP_ERR_NO_MEM;
    }

    xml_escape(audio_url, esc_url, 1024);
    xml_escape(title && title[0] ? title : "OrangeAudiobook", esc_title, 256);

    // fnmusic-miot requires audio/mpeg protocolInfo in DIDL-Lite when URL lacks .mp3 extension
    snprintf(didl, 1600,
        "<DIDL-Lite xmlns=\"urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/\" "
        "xmlns:dc=\"http://purl.org/dc/elements/1.1/\" "
        "xmlns:upnp=\"urn:schemas-upnp-org:metadata-1-0/upnp/\">"
        "<item id=\"1\" parentID=\"0\" restricted=\"1\">"
        "<dc:title>%s</dc:title>"
        "<upnp:class>object.item.audioItem.musicTrack</upnp:class>"
        "<res protocolInfo=\"http-get:*:audio/mpeg:*\">%s</res>"
        "</item></DIDL-Lite>", esc_title, esc_url);

    xml_escape(didl, esc_didl, 2400);

    snprintf(body, 3600,
        "<u:SetAVTransportURI xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\">"
        "<InstanceID>0</InstanceID>"
        "<CurrentURI>%s</CurrentURI>"
        "<CurrentURIMetaData>%s</CurrentURIMetaData>"
        "</u:SetAVTransportURI>", esc_url, esc_didl);

    char resp[512];
    esp_err_t err = soap_request(s_avt_url, "AVTransport", "SetAVTransportURI", body, resp, sizeof(resp));
    free(esc_url); free(esc_title); free(didl); free(esc_didl); free(body);
    if (err != ESP_OK) return err;

    return dlna_resume();
}

esp_err_t dlna_resume(void) {
    const char *body =
        "<u:Play xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\">"
        "<InstanceID>0</InstanceID><Speed>1</Speed></u:Play>";
    return soap_request(s_avt_url, "AVTransport", "Play", body, NULL, 0);
}

esp_err_t dlna_pause(void) {
    const char *body =
        "<u:Pause xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\">"
        "<InstanceID>0</InstanceID></u:Pause>";
    return soap_request(s_avt_url, "AVTransport", "Pause", body, NULL, 0);
}

esp_err_t dlna_stop(void) {
    const char *body =
        "<u:Stop xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\">"
        "<InstanceID>0</InstanceID></u:Stop>";
    return soap_request(s_avt_url, "AVTransport", "Stop", body, NULL, 0);
}

esp_err_t dlna_seek(int seconds) {
    if (seconds < 0) seconds = 0;
    int h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60;
    char body[320];
    snprintf(body, sizeof(body),
        "<u:Seek xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\">"
        "<InstanceID>0</InstanceID><Unit>REL_TIME</Unit>"
        "<Target>%02d:%02d:%02d</Target></u:Seek>", h, m, s);
    return soap_request(s_avt_url, "AVTransport", "Seek", body, NULL, 0);
}

esp_err_t dlna_set_volume(int vol_0_100) {
    if (vol_0_100 < 0) vol_0_100 = 0;
    if (vol_0_100 > 100) vol_0_100 = 100;
    char body[320];
    snprintf(body, sizeof(body),
        "<u:SetVolume xmlns:u=\"urn:schemas-upnp-org:service:RenderingControl:1\">"
        "<InstanceID>0</InstanceID><Channel>Master</Channel>"
        "<DesiredVolume>%d</DesiredVolume></u:SetVolume>", vol_0_100);
    return soap_request(s_rc_url, "RenderingControl", "SetVolume", body, NULL, 0);
}

esp_err_t dlna_get_position(int *pos_sec, int *dur_sec) {
    const char *body =
        "<u:GetPositionInfo xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\">"
        "<InstanceID>0</InstanceID></u:GetPositionInfo>";
    char resp[1024];
    if (soap_request(s_avt_url, "AVTransport", "GetPositionInfo", body, resp, sizeof(resp)) != ESP_OK) {
        return ESP_FAIL;
    }
    char val[32];
    if (pos_sec && extract_xml_tag(resp, "RelTime", val, sizeof(val))) {
        *pos_sec = parse_hms(val);
    }
    if (dur_sec && extract_xml_tag(resp, "TrackDuration", val, sizeof(val))) {
        *dur_sec = parse_hms(val);
    }
    return ESP_OK;
}

esp_err_t dlna_get_transport_state(bool *is_playing, bool *is_stopped) {
    const char *body =
        "<u:GetTransportInfo xmlns:u=\"urn:schemas-upnp-org:service:AVTransport:1\">"
        "<InstanceID>0</InstanceID></u:GetTransportInfo>";
    char resp[512];
    if (soap_request(s_avt_url, "AVTransport", "GetTransportInfo", body, resp, sizeof(resp)) != ESP_OK) {
        return ESP_FAIL;
    }
    char st[32];
    if (extract_xml_tag(resp, "CurrentTransportState", st, sizeof(st))) {
        if (is_playing) *is_playing = (strcmp(st, "PLAYING") == 0);
        if (is_stopped) *is_stopped = (strcmp(st, "STOPPED") == 0);
        return ESP_OK;
    }
    return ESP_FAIL;
}
