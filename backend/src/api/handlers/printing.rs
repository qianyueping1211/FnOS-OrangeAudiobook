//! Print proxy.
//!
//! Lets signed-in clients (e.g. the WeChat mini program) send a print job through the
//! Ting server, which forwards it to the print service running on the same machine.
//! The print service therefore never has to be exposed to the internet.

use axum::{
    body::Bytes,
    http::{HeaderMap, StatusCode, header},
    response::{IntoResponse, Response},
};
use std::time::Duration;

/// Largest upload accepted for printing.
pub const PRINT_BODY_LIMIT: usize = 100 * 1024 * 1024;

const DEFAULT_PRINT_SERVICE_URL: &str = "http://127.0.0.1:6310";
const PRINT_TIMEOUT: Duration = Duration::from_secs(120);

/// Base URL of the print service; override with the `PRINT_SERVICE_URL` environment variable.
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

fn json_error(status: StatusCode, message: &str) -> Response {
    (
        status,
        [(header::CONTENT_TYPE, "application/json; charset=utf-8")],
        serde_json::json!({ "success": false, "error": message }).to_string(),
    )
        .into_response()
}

/// POST /api/print - forward a multipart print job (`file` plus optional options) to the
/// local print service and relay its answer unchanged.
pub async fn print_proxy(headers: HeaderMap, body: Bytes) -> Response {
    let content_type = match headers
        .get(header::CONTENT_TYPE)
        .and_then(|value| value.to_str().ok())
        .filter(|value| {
            value
                .to_ascii_lowercase()
                .starts_with("multipart/form-data")
        }) {
        Some(value) => value.to_string(),
        None => {
            return json_error(
                StatusCode::BAD_REQUEST,
                "请求必须是 multipart/form-data，文件字段名为 file",
            );
        }
    };

    let url = format!("{}/api/print", print_service_base());
    let client = match reqwest::Client::builder().timeout(PRINT_TIMEOUT).build() {
        Ok(client) => client,
        Err(error) => {
            tracing::error!("print proxy: cannot build HTTP client: {}", error);
            return json_error(StatusCode::INTERNAL_SERVER_ERROR, "打印代理初始化失败");
        }
    };

    tracing::info!("print proxy: forwarding {} bytes to {}", body.len(), url);
    let upstream = match client
        .post(&url)
        .header(reqwest::header::CONTENT_TYPE, content_type)
        .body(body)
        .send()
        .await
    {
        Ok(response) => response,
        Err(error) => {
            tracing::warn!("print proxy: request to {} failed: {}", url, error);
            let message = if error.is_timeout() {
                "打印服务响应超时"
            } else if error.is_connect() {
                "无法连接打印服务，请确认它已在本机 6310 端口运行"
            } else {
                "打印服务请求失败"
            };
            return json_error(StatusCode::BAD_GATEWAY, message);
        }
    };

    let status =
        StatusCode::from_u16(upstream.status().as_u16()).unwrap_or(StatusCode::BAD_GATEWAY);
    let content_type = upstream
        .headers()
        .get(reqwest::header::CONTENT_TYPE)
        .and_then(|value| value.to_str().ok())
        .unwrap_or("application/json; charset=utf-8")
        .to_string();
    match upstream.bytes().await {
        Ok(bytes) => (status, [(header::CONTENT_TYPE, content_type)], bytes).into_response(),
        Err(error) => {
            tracing::warn!("print proxy: reading response failed: {}", error);
            json_error(StatusCode::BAD_GATEWAY, "读取打印服务响应失败")
        }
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
