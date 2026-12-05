//! Print service address.
//!
//! The print service runs on the NAS (port 6310 by default) and clients on the same LAN talk to
//! it directly. This endpoint only tells signed-in clients where that service is, so the address
//! does not have to be hard-coded in the client.

use axum::{
    body::Bytes,
    extract::Path,
    http::{HeaderMap, StatusCode, header},
    response::{IntoResponse, Response},
};
use std::time::Duration;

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

/// Largest upload accepted for a preview.
pub const PRINT_BODY_LIMIT: usize = 100 * 1024 * 1024;
const PREVIEW_TIMEOUT: Duration = Duration::from_secs(300);
const PAGE_TIMEOUT: Duration = Duration::from_secs(60);
const CONFIRM_TIMEOUT: Duration = Duration::from_secs(60);

fn json_error(status: StatusCode, message: &str) -> Response {
    (
        status,
        [(header::CONTENT_TYPE, "application/json; charset=utf-8")],
        serde_json::json!({ "success": false, "message": message }).to_string(),
    )
        .into_response()
}

/// Send one request to the local print service and relay its answer unchanged.
async fn forward(
    request: reqwest::RequestBuilder,
    default_content_type: &str,
    what: &str,
) -> Response {
    let upstream = match request.send().await {
        Ok(response) => response,
        Err(error) => {
            tracing::warn!("print proxy ({}): request failed: {}", what, error);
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
        .unwrap_or(default_content_type)
        .to_string();
    match upstream.bytes().await {
        Ok(bytes) => (status, [(header::CONTENT_TYPE, content_type)], bytes).into_response(),
        Err(error) => {
            tracing::warn!("print proxy ({}): reading response failed: {}", what, error);
            json_error(StatusCode::BAD_GATEWAY, "读取打印服务响应失败")
        }
    }
}

fn print_client(timeout: Duration) -> Result<reqwest::Client, Response> {
    reqwest::Client::builder()
        .timeout(timeout)
        .build()
        .map_err(|error| {
            tracing::error!("print proxy: cannot build HTTP client: {}", error);
            json_error(StatusCode::INTERNAL_SERVER_ERROR, "打印代理初始化失败")
        })
}

fn valid_token(token: &str) -> bool {
    !token.is_empty()
        && token.len() <= 128
        && token
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_')
}

/// POST /api/print/preview - upload a file (multipart, field `file`) to the print
/// service's `/api/preview` and relay `preview_token` / `page_count`.
pub async fn print_preview(headers: HeaderMap, body: Bytes) -> Response {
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
    let client = match print_client(PREVIEW_TIMEOUT) {
        Ok(client) => client,
        Err(response) => return response,
    };
    let url = format!("{}/api/preview", print_service_base());
    tracing::info!("print proxy: preview upload, {} bytes", body.len());
    forward(
        client
            .post(&url)
            .header(reqwest::header::CONTENT_TYPE, content_type)
            .body(body),
        "application/json; charset=utf-8",
        "preview",
    )
    .await
}

/// GET /api/print/page/:token/:n - one preview page image (PNG).
pub async fn print_page(Path((token, n)): Path<(String, u32)>) -> Response {
    if !valid_token(&token) || n == 0 {
        return json_error(StatusCode::BAD_REQUEST, "预览参数不正确");
    }
    let client = match print_client(PAGE_TIMEOUT) {
        Ok(client) => client,
        Err(response) => return response,
    };
    let url = format!("{}/preview/{}/page/{}.png", print_service_base(), token, n);
    forward(client.get(&url), "image/png", "page").await
}

/// POST /api/print/upload - confirm printing with a `preview_token` (form body).
pub async fn print_confirm(body: Bytes) -> Response {
    let client = match print_client(CONFIRM_TIMEOUT) {
        Ok(client) => client,
        Err(response) => return response,
    };
    let url = format!("{}/upload", print_service_base());
    forward(
        client
            .post(&url)
            .header(
                reqwest::header::CONTENT_TYPE,
                "application/x-www-form-urlencoded",
            )
            .header("X-Requested-With", "XMLHttpRequest")
            .body(body),
        "application/json; charset=utf-8",
        "confirm",
    )
    .await
}
