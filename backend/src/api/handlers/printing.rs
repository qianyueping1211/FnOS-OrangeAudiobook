//! Print service address.
//!
//! The print service runs on the NAS (port 6310 by default) and clients on the same LAN talk to
//! it directly. This endpoint only tells signed-in clients where that service is, so the address
//! does not have to be hard-coded in the client.

use axum::{
    http::{StatusCode, header},
    response::{IntoResponse, Response},
};

const DEFAULT_PRINT_SERVICE_URL: &str = "http://127.0.0.1:6310";

/// Base URL of the print service on this machine; override with `PRINT_SERVICE_URL`.
fn print_service_base() -> String {
    std::env::var("PRINT_SERVICE_URL")
        .ok()
        .map(|value| value.trim().trim_end_matches('/').to_string())
        .filter(|value| !value.is_empty())
        .unwrap_or_else(|| DEFAULT_PRINT_SERVICE_URL.to_string())
}

/// Port of the print service (taken from the configured base URL, 6310 by default).
fn print_service_port() -> u16 {
    reqwest::Url::parse(&print_service_base())
        .ok()
        .and_then(|url| url.port_or_known_default())
        .unwrap_or(6310)
}

/// LAN address of this machine: the source address the OS would use for outbound traffic.
/// Connecting a UDP socket sends no packet; it only selects the route.
fn local_lan_ip() -> Option<std::net::IpAddr> {
    let socket = std::net::UdpSocket::bind("0.0.0.0:0").ok()?;
    socket.connect("192.0.2.1:80").ok()?;
    let ip = socket.local_addr().ok()?.ip();
    if ip.is_unspecified() || ip.is_loopback() {
        None
    } else {
        Some(ip)
    }
}

/// GET /api/print/info - where a client on the same LAN can reach the print service directly.
/// `PRINT_PUBLIC_URL` overrides the detected address (e.g. when running in a container).
pub async fn print_info() -> Response {
    let upload_url = std::env::var("PRINT_PUBLIC_URL")
        .ok()
        .map(|value| value.trim().to_string())
        .filter(|value| !value.is_empty())
        .or_else(|| {
            local_lan_ip().map(|ip| format!("http://{}:{}/api/print", ip, print_service_port()))
        });
    (
        StatusCode::OK,
        [(header::CONTENT_TYPE, "application/json; charset=utf-8")],
        serde_json::json!({ "success": true, "upload_url": upload_url }).to_string(),
    )
        .into_response()
}
