#pragma once

// Copy this file to main/secrets.h (which is gitignored) and fill in your credentials.
// All fields are compiled into the firmware so the device connects and logs in automatically on boot.

#define APP_WIFI_SSID           "YOUR_24G_WIFI_SSID"
#define APP_WIFI_PASS           "YOUR_WIFI_PASSWORD"

#define APP_SERVER_URL          "https://your-audiobook-server.example.com"
#define APP_USERNAME            "admin"
#define APP_PASSWORD            "your-password"

// Optional fallback DLNA AVTransport & RenderingControl URLs (used if SSDP discovery misses)
#define APP_DLNA_DEFAULT_NAME   "DLNA Speaker"
#define APP_DLNA_AVT_URL        ""
#define APP_DLNA_RC_URL         ""

// Optional local LAN SenseVoice ASR endpoint for press-to-talk book search
#define APP_ASR_URL             "http://192.168.1.100:8780/asr"
