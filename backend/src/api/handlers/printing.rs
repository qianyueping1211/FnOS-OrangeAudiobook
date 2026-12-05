//! Print access token.
//!
//! The print service (port 6310 on the NAS) is published through a reverse proxy on its own
//! domain that only lets requests carrying a secret token through. The token is kept on the
//! Ting server (environment variable `PRINT_TOKEN`); signed-in clients such as the WeChat mini
//! program ask for it here instead of having it written into the client.

use axum::{
    http::{StatusCode, header},
    response::{IntoResponse, Response},
};

fn env_value(name: &str) -> Option<String> {
    std::env::var(name)
        .ok()
        .map(|value| value.trim().to_string())
        .filter(|value| !value.is_empty())
}

/// GET /api/print/token (alias: /api/print/info) - token for the print domain and, optionally, the print URL.
///
/// `PRINT_TOKEN` is the secret the reverse proxy checks (request header `X-Print-Token`).
/// `PRINT_PUBLIC_URL` (optional, e.g. `https://print.example.com`) overrides the address the
/// client would otherwise derive from the Ting address.
pub async fn print_info() -> Response {
    let token = env_value("PRINT_TOKEN");
    let url = env_value("PRINT_PUBLIC_URL").map(|value| value.trim_end_matches('/').to_string());
    (
        StatusCode::OK,
        [(header::CONTENT_TYPE, "application/json; charset=utf-8")],
        serde_json::json!({ "success": true, "token": token, "url": url }).to_string(),
    )
        .into_response()
}
