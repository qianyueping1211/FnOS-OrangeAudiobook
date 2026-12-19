//! Plugin inventory, lifecycle operations and configuration endpoints.

use super::authorization::{
    is_admin_user, plugin_visible_to_user, require_plugin_system_write, require_plugin_visible,
};
use crate::api::models::{
    PluginConfigResponse, PluginDependencyResponse, PluginDetailResponse, PluginInfoResponse,
    PluginStatsResponse, ReloadPluginResponse, UninstallPluginResponse, UpdatePluginConfigRequest,
    UpdatePluginConfigResponse,
};
use crate::api::state::AppState;
use crate::auth::middleware::AuthUser;
use crate::core::app::error::LookupErrorKind;
use crate::core::app::error::{Result, TingError};
use axum::{
    Json,
    extract::{Path, State},
    http::StatusCode,
    response::IntoResponse,
};

/// Handler for GET /api/v1/plugins - List plugins visible to the current user
pub async fn list_plugins(
    State(state): State<AppState>,
    user: AuthUser,
) -> Result<impl IntoResponse> {
    let is_admin = is_admin_user(&user);
    let plugins = state.plugin_manager.list_plugins().await;

    let plugin_responses: Vec<PluginInfoResponse> = plugins
        .into_iter()
        .filter(|info| plugin_visible_to_user(info.admin_only, is_admin))
        .map(|info| PluginInfoResponse {
            id: info.id,
            name: info.name,
            version: info.version,
            runtime: info.runtime,
            author: Some(info.author),
            description: Some(info.description),
            description_i18n: info.description_i18n,
            is_enabled: true, // All loaded plugins are enabled
            state: format!("{:?}", info.state).to_lowercase(),
            error: info.error,
            stats: Some(PluginStatsResponse {
                total_calls: info.total_calls,
                successful_calls: info.successful_calls,
                failed_calls: info.failed_calls,
                avg_execution_time_ms: 0.0, // Not available in PluginInfo
            }),
            config_schema: info.config_schema,
            permissions: Some(info.permissions),
            license: info.license,
            repo: info.repo,
            min_core_version: info.min_core_version,
            min_flutter_version: info.min_flutter_version,
            admin_only: info.admin_only,
            scraper: info.scraper,
            capabilities: info.capabilities,
        })
        .collect();

    Ok(Json(plugin_responses))
}

/// Handler for GET /api/v1/plugins/:id - Get plugin details
pub async fn get_plugin_detail(
    State(state): State<AppState>,
    user: AuthUser,
    Path(id): Path<String>,
) -> Result<impl IntoResponse> {
    let plugin = state.plugin_manager.get_plugin(&id)?;
    let metadata = plugin;
    require_plugin_visible(&metadata, &user)?;

    let plugins = state.plugin_manager.list_plugins().await;
    let plugin_info = plugins.into_iter().find(|p| p.id == id).ok_or_else(|| {
        TingError::plugin_not_found(
            LookupErrorKind::Plugin,
            "get_plugin_detail::plugin_not_found",
            id.clone(),
        )
    })?;

    let response = PluginDetailResponse {
        id: plugin_info.id.clone(),
        name: metadata.name.clone(),
        version: metadata.version.to_string(),
        runtime: metadata.runtime.clone(),
        author: Some(metadata.author.clone()),
        description: Some(metadata.description.clone()),
        description_i18n: metadata.description_i18n.clone(),
        license: metadata.license.clone(),
        repo: metadata.repo.clone(),
        min_core_version: metadata.min_core_version.clone(),
        min_flutter_version: metadata.min_flutter_version.clone(),
        admin_only: metadata.admin_only,
        is_enabled: true, // All loaded plugins are enabled
        state: format!("{:?}", plugin_info.state).to_lowercase(),
        error: plugin_info.error.clone(),
        entry_point: metadata.entry_point.clone(),
        dependencies: metadata
            .dependencies
            .iter()
            .map(|dep| PluginDependencyResponse {
                plugin_name: dep.plugin_name.clone(),
                version_requirement: dep.version_requirement.to_string(),
            })
            .collect(),
        permissions: metadata.permissions.clone(),
        supported_extensions: metadata.supported_extensions.clone(),
        config_schema: metadata.config_schema.clone(),
        scraper: metadata.scraper.clone(),
        capabilities: metadata.effective_capabilities(),
        stats: Some(PluginStatsResponse {
            total_calls: plugin_info.total_calls,
            successful_calls: plugin_info.successful_calls,
            failed_calls: plugin_info.failed_calls,
            avg_execution_time_ms: 0.0, // Not available in PluginInfo
        }),
    };

    Ok(Json(response))
}

/// Handler for POST /api/v1/plugins/:id/reload - Reload a plugin
pub async fn reload_plugin(
    State(state): State<AppState>,
    user: AuthUser,
    Path(id): Path<String>,
) -> Result<impl IntoResponse> {
    require_plugin_system_write(&user)?;

    let metadata = state.plugin_manager.get_plugin(&id).map_err(|_| {
        TingError::plugin_not_found(
            LookupErrorKind::Plugin,
            "reload_plugin::plugin_not_found",
            id.clone(),
        )
    })?;
    require_plugin_visible(&metadata, &user)?;

    state.plugin_manager.reload_plugin(&id).await?;

    Ok(Json(ReloadPluginResponse {
        message: format!("Plugin {} reloaded successfully", id),
    }))
}

/// Handler for DELETE /api/v1/plugins/:id - Uninstall a plugin
pub async fn uninstall_plugin(
    State(state): State<AppState>,
    user: AuthUser,
    Path(id): Path<String>,
) -> Result<impl IntoResponse> {
    require_plugin_system_write(&user)?;

    let metadata = state.plugin_manager.get_plugin(&id).map_err(|_| {
        TingError::plugin_not_found(
            LookupErrorKind::Plugin,
            "uninstall_plugin::plugin_not_found",
            id.clone(),
        )
    })?;
    require_plugin_visible(&metadata, &user)?;

    state.plugin_manager.uninstall_plugin(&id).await?;

    Ok((
        StatusCode::OK,
        Json(UninstallPluginResponse {
            message: format!("Plugin {} uninstalled successfully", id),
        }),
    ))
}

/// Handler for GET /api/v1/plugins/:id/config - Get plugin configuration
pub async fn get_plugin_config(
    State(state): State<AppState>,
    user: AuthUser,
    Path(id): Path<String>,
) -> Result<impl IntoResponse> {
    let metadata = state.plugin_manager.get_plugin(&id).map_err(|_| {
        TingError::plugin_not_found(
            LookupErrorKind::Plugin,
            "get_plugin_config::plugin_not_found",
            id.clone(),
        )
    })?;
    require_plugin_visible(&metadata, &user)?;

    if let Some(ref schema) = metadata.config_schema {
        let defaults = crate::plugin::config::schema_defaults(schema);
        state.config_manager.ensure_config(
            id.clone(),
            metadata.name.clone(),
            Some(schema.clone()),
            defaults,
        )?;
    }

    let config = state
        .config_manager
        .get_redacted_config(&id)
        .unwrap_or_else(|_| serde_json::json!({}));

    Ok(Json(PluginConfigResponse {
        plugin_id: id,
        config,
    }))
}

/// Handler for PUT /api/v1/plugins/:id/config - Update plugin configuration
pub async fn update_plugin_config(
    State(state): State<AppState>,
    user: AuthUser,
    Path(id): Path<String>,
    Json(req): Json<UpdatePluginConfigRequest>,
) -> Result<impl IntoResponse> {
    require_plugin_system_write(&user)?;

    let metadata = state.plugin_manager.get_plugin(&id).map_err(|_| {
        TingError::plugin_not_found(
            LookupErrorKind::Plugin,
            "update_plugin_config::plugin_not_found",
            id.clone(),
        )
    })?;
    require_plugin_visible(&metadata, &user)?;

    // Auto-initialize or sync config schema before preserving encrypted fields.
    if let Some(ref schema) = metadata.config_schema {
        let defaults = crate::plugin::config::schema_defaults(schema);
        state.config_manager.ensure_config(
            id.clone(),
            metadata.name.clone(),
            Some(schema.clone()),
            defaults,
        )?;
    }

    let config = state
        .config_manager
        .merge_preserved_sensitive_fields(&id, req.config)?;
    state.config_manager.update_config(&id, config)?;
    state.plugin_manager.apply_plugin_config(&id).await?;

    Ok(Json(UpdatePluginConfigResponse {
        message: format!("Plugin {} configuration updated successfully", id),
    }))
}

#[derive(Debug, serde::Deserialize, Default)]
pub struct TestPluginSourceRequest {
    pub config: Option<serde_json::Value>,
    pub query: Option<String>,
}

#[derive(Debug, serde::Serialize)]
pub struct SourceCheckStep {
    pub name: String,
    pub ok: bool,
    pub elapsed_ms: u64,
    pub detail: String,
}

#[derive(Debug, serde::Serialize)]
pub struct TestPluginSourceResponse {
    pub ok: bool,
    pub checks: Vec<SourceCheckStep>,
}

/// Handler for POST /api/v1/plugins/:id/test-source - End-to-end health check for book-source plugins
pub async fn test_plugin_source(
    State(state): State<AppState>,
    user: AuthUser,
    Path(id): Path<String>,
    body: Option<Json<TestPluginSourceRequest>>,
) -> Result<impl IntoResponse> {
    use crate::plugin::sandbox::Permission;
    use std::time::Instant;
    use ting_plugin_contract::capability::MetadataOperation;
    use ting_plugin_contract::scraper::MediaSourceDescriptor;
    use tokio::io::AsyncReadExt;

    require_plugin_system_write(&user)?;

    let metadata = state.plugin_manager.get_plugin(&id).map_err(|_| {
        TingError::plugin_not_found(
            LookupErrorKind::Plugin,
            "test_plugin_source::plugin_not_found",
            id.clone(),
        )
    })?;
    require_plugin_visible(&metadata, &user)?;

    let req = body.map(|Json(v)| v).unwrap_or_default();

    // 若携带了当前表单配置，先保存并热重载插件以检测最新地址
    if let Some(raw_config) = req.config {
        if let Some(ref schema) = metadata.config_schema {
            let defaults = crate::plugin::config::schema_defaults(schema);
            state.config_manager.ensure_config(
                id.clone(),
                metadata.name.clone(),
                Some(schema.clone()),
                defaults,
            )?;
        }
        let merged = state
            .config_manager
            .merge_preserved_sensitive_fields(&id, raw_config)?;
        state.config_manager.update_config(&id, merged)?;
        state.plugin_manager.apply_plugin_config(&id).await?;
    }

    let mut checks = Vec::new();
    let keyword = req
        .query
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("论语")
        .to_string();

    // 1. 搜索接口
    let t0 = Instant::now();
    let search_res = state
        .plugin_manager
        .invoke_metadata(
            &id,
            MetadataOperation::Search,
            serde_json::json!({
                "title": keyword,
                "page": 1,
                "page_size": 5,
                "author": null,
                "narrator": null,
                "filters": {}
            }),
        )
        .await;
    let mut picked_book_id: Option<String> = None;
    let mut picked_book_url: Option<String> = None;
    match search_res {
        Ok(val) => {
            let items = val.get("items").and_then(|v| v.as_array());
            let count = items.map(|a| a.len()).unwrap_or(0);
            if let Some(first) = items.and_then(|a| a.first()) {
                picked_book_id = first.get("id").and_then(|v| v.as_str()).map(String::from);
                picked_book_url = first
                    .get("source_url")
                    .and_then(|v| v.as_str())
                    .map(String::from);
            }
            let ok = count > 0 && (picked_book_id.is_some() || picked_book_url.is_some());
            checks.push(SourceCheckStep {
                name: "搜索接口".to_string(),
                ok,
                elapsed_ms: t0.elapsed().as_millis() as u64,
                detail: if ok {
                    format!("返回 {count} 本免费结果")
                } else {
                    "接口有响应，但未返回可用书籍".to_string()
                },
            });
        }
        Err(err) => {
            checks.push(SourceCheckStep {
                name: "搜索接口".to_string(),
                ok: false,
                elapsed_ms: t0.elapsed().as_millis() as u64,
                detail: err.to_string(),
            });
        }
    }

    // 2. 详情与章节接口
    let mut picked_chapter_id: Option<String> = None;
    if picked_book_id.is_some() || picked_book_url.is_some() {
        let t1 = Instant::now();
        let detail_res = state
            .plugin_manager
            .invoke_metadata(
                &id,
                MetadataOperation::Detail,
                serde_json::json!({
                    "id": picked_book_id,
                    "url": picked_book_url
                }),
            )
            .await;
        match detail_res {
            Ok(val) => {
                let chapters = val.get("chapters").and_then(|v| v.as_array());
                let count = chapters.map(|a| a.len()).unwrap_or(0);
                picked_chapter_id = chapters
                    .and_then(|a| a.first())
                    .and_then(|c| c.get("id"))
                    .and_then(|v| v.as_str())
                    .map(String::from);
                let ok = picked_chapter_id.is_some();
                checks.push(SourceCheckStep {
                    name: "专辑详情与章节".to_string(),
                    ok,
                    elapsed_ms: t1.elapsed().as_millis() as u64,
                    detail: if ok {
                        format!("拿到 {count} 个可播章节")
                    } else {
                        "未返回可播放章节".to_string()
                    },
                });
            }
            Err(err) => {
                checks.push(SourceCheckStep {
                    name: "专辑详情与章节".to_string(),
                    ok: false,
                    elapsed_ms: t1.elapsed().as_millis() as u64,
                    detail: err.to_string(),
                });
            }
        }
    }

    // 3. 音频直链解析
    let mut resolved_desc: Option<MediaSourceDescriptor> = None;
    if let Some(chapter_id) = picked_chapter_id {
        let t2 = Instant::now();
        let audio_res = state
            .plugin_manager
            .invoke_metadata(
                &id,
                MetadataOperation::ResolveAudio,
                serde_json::json!({ "chapter_id": chapter_id }),
            )
            .await;
        match audio_res {
            Ok(val) => match serde_json::from_value::<MediaSourceDescriptor>(val) {
                Ok(desc) => {
                    let mime = desc.mime.clone().unwrap_or_else(|| "audio".to_string());
                    checks.push(SourceCheckStep {
                        name: "音频直链解析".to_string(),
                        ok: true,
                        elapsed_ms: t2.elapsed().as_millis() as u64,
                        detail: format!("解析成功（{mime}）"),
                    });
                    resolved_desc = Some(desc);
                }
                Err(err) => {
                    checks.push(SourceCheckStep {
                        name: "音频直链解析".to_string(),
                        ok: false,
                        elapsed_ms: t2.elapsed().as_millis() as u64,
                        detail: format!("返回结构无效：{err}"),
                    });
                }
            },
            Err(err) => {
                checks.push(SourceCheckStep {
                    name: "音频直链解析".to_string(),
                    ok: false,
                    elapsed_ms: t2.elapsed().as_millis() as u64,
                    detail: err.to_string(),
                });
            }
        }
    }

    // 4. 音频流字节探活（Range: 0-1023）
    if let Some(desc) = resolved_desc {
        let t3 = Instant::now();
        let allowed_domains: Vec<String> = metadata
            .permissions
            .iter()
            .filter_map(|p| match p {
                Permission::NetworkAccess { domain } => Some(domain.clone()),
                _ => None,
            })
            .collect();
        match state
            .storage_service
            .get_http_reader(
                &desc.url,
                Some((0, 1023)),
                Some(&desc.headers),
                Some(&allowed_domains),
            )
            .await
        {
            Ok((mut reader, total)) => {
                let mut buf = [0u8; 512];
                match reader.read(&mut buf).await {
                    Ok(n) if n > 0 => {
                        checks.push(SourceCheckStep {
                            name: "音频流连通性".to_string(),
                            ok: true,
                            elapsed_ms: t3.elapsed().as_millis() as u64,
                            detail: format!("已读取 {n} B（总长 {} KB）", total / 1024),
                        });
                    }
                    Ok(_) => {
                        checks.push(SourceCheckStep {
                            name: "音频流连通性".to_string(),
                            ok: false,
                            elapsed_ms: t3.elapsed().as_millis() as u64,
                            detail: "音频流返回 0 字节".to_string(),
                        });
                    }
                    Err(err) => {
                        checks.push(SourceCheckStep {
                            name: "音频流连通性".to_string(),
                            ok: false,
                            elapsed_ms: t3.elapsed().as_millis() as u64,
                            detail: format!("读取音频失败：{err}"),
                        });
                    }
                }
            }
            Err(err) => {
                checks.push(SourceCheckStep {
                    name: "音频流连通性".to_string(),
                    ok: false,
                    elapsed_ms: t3.elapsed().as_millis() as u64,
                    detail: format!("无法打开音频流：{err}"),
                });
            }
        }
    }

    let all_ok = !checks.is_empty() && checks.iter().all(|c| c.ok);
    Ok(Json(TestPluginSourceResponse { ok: all_ok, checks }))
}
