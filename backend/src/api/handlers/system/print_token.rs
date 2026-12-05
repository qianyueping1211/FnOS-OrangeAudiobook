//! Print service token.
//!
//! Administrators store the token that clients (the WeChat mini program) send to the NAS
//! print service as `X-Print-Token`. The admin page only ever receives a masked value; the
//! full token is returned to signed-in clients that need to print.

use crate::api::require_admin;
use crate::api::state::AppState;
use crate::auth::middleware::AuthUser;
use crate::core::app::error::{InputErrorKind, Result, TingError};
use crate::db::repository::system_settings::PRINT_SERVICE_TOKEN_KEY;
use axum::{Json, extract::State};
use serde::{Deserialize, Serialize};

const MAX_TOKEN_CHARS: usize = 512;

/// What the admin page sees: whether a token is set and a masked form of it.
#[derive(Debug, Serialize)]
pub struct PrintTokenStatus {
    pub configured: bool,
    pub masked: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct UpdatePrintTokenRequest {
    /// New token; an empty string clears it.
    pub token: String,
}

/// Returned to signed-in clients so they can authenticate to the print service.
#[derive(Debug, Serialize)]
pub struct PrintTokenResponse {
    pub success: bool,
    pub token: Option<String>,
}

/// Keep the first 20% and last 20% of the characters and replace the middle with `*`.
pub fn mask_token(token: &str) -> String {
    let chars: Vec<char> = token.chars().collect();
    let visible = chars.len() / 5;
    let hidden = chars.len() - 2 * visible;
    let mut masked: String = chars[..visible].iter().collect();
    masked.push_str(&"*".repeat(hidden));
    masked.extend(&chars[chars.len() - visible..]);
    masked
}

async fn stored_token(state: &AppState) -> Result<Option<String>> {
    Ok(state
        .system_settings_repo
        .get(PRINT_SERVICE_TOKEN_KEY)
        .await?
        .filter(|token| !token.is_empty()))
}

fn status(token: Option<&str>) -> PrintTokenStatus {
    PrintTokenStatus {
        configured: token.is_some(),
        masked: token.map(mask_token),
    }
}

/// GET /api/system/print-token - masked token for the admin page (administrators only).
pub async fn get_print_token_status(
    State(state): State<AppState>,
    user: AuthUser,
) -> Result<Json<PrintTokenStatus>> {
    require_admin(&user)?;
    let token = stored_token(&state).await?;
    Ok(Json(status(token.as_deref())))
}

/// PUT /api/system/print-token - save or clear the token (administrators only).
pub async fn update_print_token(
    State(state): State<AppState>,
    user: AuthUser,
    Json(request): Json<UpdatePrintTokenRequest>,
) -> Result<Json<PrintTokenStatus>> {
    require_admin(&user)?;
    let token = request.token.trim();
    if token.chars().count() > MAX_TOKEN_CHARS || token.chars().any(char::is_control) {
        return Err(TingError::invalid_request(
            InputErrorKind::InvalidValue,
            "update_print_token::invalid",
            "打印服务 token 不能超过 512 个字符，也不能包含换行等控制字符".to_string(),
        ));
    }
    if token.is_empty() {
        state
            .system_settings_repo
            .delete(PRINT_SERVICE_TOKEN_KEY)
            .await?;
    } else {
        state
            .system_settings_repo
            .set(PRINT_SERVICE_TOKEN_KEY, token)
            .await?;
    }
    let token = stored_token(&state).await?;
    Ok(Json(status(token.as_deref())))
}

/// GET /api/print/token - full token for signed-in clients (e.g. the WeChat mini program).
pub async fn get_print_token(
    State(state): State<AppState>,
    _user: AuthUser,
) -> Result<Json<PrintTokenResponse>> {
    Ok(Json(PrintTokenResponse {
        success: true,
        token: stored_token(&state).await?,
    }))
}

#[cfg(test)]
mod tests {
    use super::mask_token;

    #[test]
    fn keeps_first_and_last_fifth_visible() {
        assert_eq!(mask_token("abcdefghij"), "ab******ij");
        assert_eq!(mask_token("0123456789abcdefghij"), "0123************ghij");
        assert_eq!(mask_token("abcdefghijk"), "ab*******jk");
    }

    #[test]
    fn short_tokens_are_fully_masked() {
        assert_eq!(mask_token("abcd"), "****");
        assert_eq!(mask_token("a"), "*");
        assert_eq!(mask_token(""), "");
    }

    #[test]
    fn counts_characters_not_bytes() {
        assert_eq!(mask_token("打印服务令牌一二三四"), "打印******三四");
    }
}
