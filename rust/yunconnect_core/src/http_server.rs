use crate::events::{
    push_event, register_pending_approval, remove_pending_approval, CoreEvent, ItemSummary,
    PeerSummary, SavedTempItem,
};
use crate::http_utils::{
    constant_time_eq, read_body_bounded, read_http_head, sanitize_file_name,
    sanitize_relative_path, ChunkedBodyReader, ParsedHttpHead,
};
use crate::tls::{build_server_config, tune_tcp_stream};
use once_cell::sync::Lazy;
use ring::digest::{Context as Sha256Context, SHA256};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::{Arc, Mutex as StdMutex};
use std::time::{Duration, Instant};
use tokio::fs::{self, File};
use tokio::io::{AsyncReadExt, AsyncWrite, AsyncWriteExt, BufWriter};
use tokio::net::TcpListener;
use tokio::sync::{oneshot, Mutex, RwLock};
use tokio_rustls::TlsAcceptor;
use uuid::Uuid;

const APPROVAL_TIMEOUT: Duration = Duration::from_secs(60);
const UPLOAD_IDLE_TIMEOUT: Duration = Duration::from_secs(30);
const IO_CHUNK_SIZE: usize = 2 * 1024 * 1024; // 2 MB write buffer

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SelfDeviceConfig {
    pub alias: String,
    pub device_type: String,
    pub fingerprint: String,
    pub port: u16,
    pub protocol_version: String,
    pub auto_accept: bool,
    pub temp_root: String,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct PrepareUploadPayload {
    info: IncomingInfoJson,
    files: HashMap<String, IncomingItemJson>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct IncomingInfoJson {
    alias: String,
    #[serde(default = "default_device_type")]
    device_type: String,
    fingerprint: String,
    port: u16,
    #[serde(default = "default_proto")]
    protocol_version: String,
}

fn default_device_type() -> String {
    "unknown".to_string()
}

fn default_proto() -> String {
    "1".to_string()
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct IncomingItemJson {
    id: String,
    file_name: String,
    #[serde(default)]
    relative_path: Option<String>,
    size: u64,
    #[serde(default = "default_mime")]
    mime_type: String,
    #[serde(default)]
    is_text: bool,
    #[serde(default)]
    preview: Option<String>,
}

fn default_mime() -> String {
    "application/octet-stream".to_string()
}

struct ActiveSession {
    session_id: String,
    peer: PeerSummary,
    items: Vec<ItemSummary>,
    tokens: HashMap<String, String>,
    item_map: HashMap<String, ItemSummary>,
    temp_dir: Option<PathBuf>,
    started_at: Instant,
    last_emit: Instant,
    cancelled: bool,
    completed_files: usize,
    completed_bytes: u64,
    in_flight_bytes: HashMap<String, u64>,
    current_file_name: Option<String>,
    received_texts: Vec<String>,
    saved_temp_items: Vec<SavedTempItem>,
}

impl ActiveSession {
    fn build_progress(
        &self,
        status: &str,
        error_message: Option<String>,
    ) -> CoreEvent {
        let in_flight: u64 = self.in_flight_bytes.values().sum();
        let total_received = self.completed_bytes.saturating_add(in_flight);
        let total_bytes: u64 = self.items.iter().map(|i| i.size).sum();
        let elapsed = self.started_at.elapsed().as_secs_f64();
        let speed = if elapsed > 0.05 {
            (total_received as f64) / elapsed
        } else {
            0.0
        };
        CoreEvent::TransferProgress {
            session_id: self.session_id.clone(),
            direction: "receive".to_string(),
            source: "yunconnect".to_string(),
            peer: self.peer.clone(),
            status: status.to_string(),
            items: self.items.clone(),
            current_file_name: self.current_file_name.clone(),
            completed_files: self.completed_files,
            total_files: self.items.len(),
            transferred_bytes: if status == "completed" {
                total_bytes
            } else {
                total_received
            },
            total_bytes,
            bytes_per_second: if status == "completed" && elapsed > 0.05 {
                (total_bytes as f64) / elapsed
            } else {
                speed
            },
            received_texts: if status == "completed" {
                self.received_texts.clone()
            } else {
                Vec::new()
            },
            saved_temp_items: if status == "completed" {
                self.saved_temp_items.clone()
            } else {
                Vec::new()
            },
            error_message,
        }
    }
}

struct ServerShared {
    config: RwLock<SelfDeviceConfig>,
    pending_id: Mutex<Option<String>>,
    active_session: Mutex<Option<ActiveSession>>,
}

struct ServerHandle {
    bound_port: u16,
    shared: Arc<ServerShared>,
    shutdown_tx: Option<oneshot::Sender<()>>,
    task: tokio::task::JoinHandle<()>,
}

static SERVER_HANDLE: Lazy<StdMutex<Option<ServerHandle>>> = Lazy::new(|| StdMutex::new(None));

pub async fn start_https_server(
    rt: &tokio::runtime::Handle,
    cert_pem: &str,
    key_pem: &str,
    cfg: SelfDeviceConfig,
) -> Result<u16, String> {
    stop_https_server().await;

    let tls_cfg = build_server_config(cert_pem, key_pem)?;
    let acceptor = TlsAcceptor::from(tls_cfg);

    let std_listener = std::net::TcpListener::bind(("0.0.0.0", cfg.port))
        .map_err(|e| format!("Bind port {} failed: {e}", cfg.port))?;
    std_listener
        .set_nonblocking(true)
        .map_err(|e| format!("set_nonblocking failed: {e}"))?;
    let listener = TcpListener::from_std(std_listener)
        .map_err(|e| format!("TcpListener::from_std failed: {e}"))?;
    let bound_port = listener
        .local_addr()
        .map_err(|e| format!("local_addr failed: {e}"))?
        .port();

    let mut effective_cfg = cfg;
    effective_cfg.port = bound_port;

    let shared = Arc::new(ServerShared {
        config: RwLock::new(effective_cfg),
        pending_id: Mutex::new(None),
        active_session: Mutex::new(None),
    });

    let (shutdown_tx, mut shutdown_rx) = oneshot::channel::<()>();
    let shared_clone = Arc::clone(&shared);

    let task = rt.spawn(async move {
        loop {
            tokio::select! {
                _ = &mut shutdown_rx => {
                    break;
                }
                accept_res = listener.accept() => {
                    let (tcp, peer_addr) = match accept_res {
                        Ok(pair) => pair,
                        Err(_) => continue,
                    };
                    if let Ok(std_ref) = tcp.into_std() {
                        tune_tcp_stream(&std_ref);
                        if let Ok(tuned) = tokio::net::TcpStream::from_std(std_ref) {
                            let acceptor_c = acceptor.clone();
                            let shared_c = Arc::clone(&shared_clone);
                            let peer_ip = peer_addr.ip().to_string();
                            tokio::spawn(async move {
                                if let Ok(mut tls_stream) = acceptor_c.accept(tuned).await {
                                    handle_connection(&mut tls_stream, &peer_ip, &shared_c).await;
                                }
                            });
                        }
                    }
                }
            }
        }
    });

    if let Ok(mut slot) = SERVER_HANDLE.lock() {
        *slot = Some(ServerHandle {
            bound_port,
            shared,
            shutdown_tx: Some(shutdown_tx),
            task,
        });
    }
    Ok(bound_port)
}

pub fn update_server_info(alias: String, auto_accept: bool) {
    let shared = if let Ok(guard) = SERVER_HANDLE.lock() {
        guard.as_ref().map(|h| Arc::clone(&h.shared))
    } else {
        None
    };
    if let Some(shared) = shared {
        if let Ok(mut w) = shared.config.try_write() {
            if !alias.trim().is_empty() {
                w.alias = alias.trim().to_string();
            }
            w.auto_accept = auto_accept;
        }
    }
}

pub async fn cancel_active_receive() {
    let shared = if let Ok(guard) = SERVER_HANDLE.lock() {
        guard.as_ref().map(|h| Arc::clone(&h.shared))
    } else {
        None
    };
    if let Some(shared) = shared {
        if let Some(req_id) = shared.pending_id.lock().await.take() {
            crate::events::resolve_pending_approval(&req_id, false);
        }
        let mut active = shared.active_session.lock().await;
        if let Some(mut sess) = active.take() {
            sess.cancelled = true;
            sess.tokens.clear();
            push_event(sess.build_progress("cancelled", None));
            if let Some(dir) = sess.temp_dir.take() {
                let _ = fs::remove_dir_all(dir).await;
            }
        }
    }
}

pub async fn stop_https_server() {
    let prev = if let Ok(mut slot) = SERVER_HANDLE.lock() {
        slot.take()
    } else {
        None
    };
    if let Some(mut handle) = prev {
        if let Some(tx) = handle.shutdown_tx.take() {
            let _ = tx.send(());
        }
        let _ = tokio::time::timeout(Duration::from_millis(400), &mut handle.task).await;
        handle.task.abort();
    }
}

pub fn current_server_port() -> Option<u16> {
    SERVER_HANDLE
        .lock()
        .ok()
        .and_then(|g| g.as_ref().map(|h| h.bound_port))
}

async fn handle_connection(
    stream: &mut tokio_rustls::server::TlsStream<tokio::net::TcpStream>,
    peer_ip: &str,
    shared: &Arc<ServerShared>,
) {
    let mut pending_leftover: Vec<u8> = Vec::new();
    loop {
        let head = match if pending_leftover.is_empty() {
            read_http_head(stream).await
        } else {
            let mut prefix = std::mem::take(&mut pending_leftover);
            let mut joined = PrefixReader {
                prefix: &mut prefix,
                inner: stream,
            };
            read_http_head(&mut joined).await
        } {
            Ok(Some(h)) => h,
            Ok(None) | Err(_) => break,
        };

        let close_after = head.connection_close;
        let next_leftover = dispatch_request(stream, head, peer_ip, shared).await;
        match next_leftover {
            Ok(rest) => pending_leftover = rest,
            Err(_) => break,
        }
        if close_after {
            break;
        }
    }
}

async fn dispatch_request(
    stream: &mut tokio_rustls::server::TlsStream<tokio::net::TcpStream>,
    head: ParsedHttpHead,
    peer_ip: &str,
    shared: &Arc<ServerShared>,
) -> Result<Vec<u8>, ()> {
    if head.method == "GET" && head.path == "/api/v1/info" {
        let (_, leftover) = read_body_bounded(stream, &head, 64 * 1024)
            .await
            .map_err(|_| ())?;
        let cfg = shared.config.read().await;
        let body = serde_json::json!({
            "alias": cfg.alias,
            "deviceType": cfg.device_type,
            "fingerprint": cfg.fingerprint,
            "port": cfg.port,
            "protocolVersion": cfg.protocol_version,
        })
        .to_string();
        write_json_response(stream, 200, "OK", &body).await?;
        return Ok(leftover);
    }

    if head.method == "POST" && head.path == "/api/v1/prepare-upload" {
        return handle_prepare(stream, head, peer_ip, shared).await;
    }

    if head.method == "POST" && head.path == "/api/v1/upload" {
        return handle_upload(stream, head, shared).await;
    }

    if head.method == "POST" && head.path == "/api/v1/cancel" {
        let (_, leftover) = read_body_bounded(stream, &head, 64 * 1024)
            .await
            .map_err(|_| ())?;
        let sid = head.query.get("sessionId").cloned();
        let should_cancel = {
            let active = shared.active_session.lock().await;
            active
                .as_ref()
                .map(|s| sid.as_deref().map(|q| q == s.session_id).unwrap_or(true))
                .unwrap_or(false)
        };
        if should_cancel {
            cancel_active_receive().await;
        }
        write_json_response(stream, 200, "OK", r#"{"status":"ok"}"#).await?;
        return Ok(leftover);
    }

    let (_, leftover) = read_body_bounded(stream, &head, 64 * 1024)
        .await
        .map_err(|_| ())?;
    write_json_response(stream, 404, "Not Found", r#"{"error":"not_found"}"#).await?;
    Ok(leftover)
}

async fn handle_prepare(
    stream: &mut tokio_rustls::server::TlsStream<tokio::net::TcpStream>,
    head: ParsedHttpHead,
    peer_ip: &str,
    shared: &Arc<ServerShared>,
) -> Result<Vec<u8>, ()> {
    let (body_bytes, leftover) = match read_body_bounded(stream, &head, 2 * 1024 * 1024).await {
        Ok(res) => res,
        Err(e) => {
            let err_json = serde_json::json!({"error":"invalid_request","message":e}).to_string();
            write_json_response(stream, 400, "Bad Request", &err_json).await?;
            return Err(());
        }
    };

    if shared.pending_id.lock().await.is_some() || shared.active_session.lock().await.is_some() {
        write_json_response(stream, 409, "Conflict", r#"{"error":"busy"}"#).await?;
        return Ok(leftover);
    }

    let parsed = match serde_json::from_slice::<PrepareUploadPayload>(&body_bytes) {
        Ok(v) if !v.files.is_empty() && v.files.len() <= 5000 => v,
        _ => {
            write_json_response(
                stream,
                400,
                "Bad Request",
                r#"{"error":"invalid_json","message":"Invalid prepare-upload payload"}"#,
            )
            .await?;
            return Ok(leftover);
        }
    };

    let sender = PeerSummary {
        alias: parsed.info.alias,
        device_type: parsed.info.device_type,
        fingerprint: parsed.info.fingerprint,
        port: parsed.info.port,
        ip: Some(peer_ip.to_string()),
        protocol_version: parsed.info.protocol_version,
    };

    let mut items = Vec::with_capacity(parsed.files.len());
    let mut item_map = HashMap::with_capacity(parsed.files.len());
    let mut total_bytes: u64 = 0;

    for raw_item in parsed.files.into_values() {
        let safe_name = sanitize_file_name(&raw_item.file_name);
        let safe_rel = sanitize_relative_path(
            raw_item.relative_path.as_deref().unwrap_or(&safe_name),
            &safe_name,
        );
        let preview = raw_item.preview.map(|p| {
            if p.chars().count() > 200 {
                format!("{}…", p.chars().take(200).collect::<String>())
            } else {
                p
            }
        });
        total_bytes = total_bytes.saturating_add(raw_item.size);
        let summary = ItemSummary {
            id: raw_item.id.clone(),
            file_name: safe_name,
            relative_path: safe_rel,
            size: raw_item.size,
            mime_type: raw_item.mime_type,
            is_text: raw_item.is_text,
            preview,
        };
        item_map.insert(raw_item.id, summary.clone());
        items.push(summary);
    }

    let auto_accept = shared.config.read().await.auto_accept;
    let accepted = if auto_accept {
        true
    } else {
        let request_id = Uuid::new_v4().to_string();
        *shared.pending_id.lock().await = Some(request_id.clone());
        let rx = register_pending_approval(request_id.clone());

        push_event(CoreEvent::IncomingRequest {
            request_id: request_id.clone(),
            source: "yunconnect".to_string(),
            pin_code: None,
            sender: sender.clone(),
            items: items.clone(),
            total_bytes,
        });

        let wait_res = tokio::time::timeout(APPROVAL_TIMEOUT, rx).await;
        *shared.pending_id.lock().await = None;
        remove_pending_approval(&request_id);

        match wait_res {
            Ok(Ok(ans)) => ans,
            Ok(Err(_)) => false,
            Err(_) => {
                push_event(CoreEvent::RequestDismissed { request_id });
                write_json_response(stream, 408, "Request Timeout", r#"{"error":"timeout"}"#)
                    .await?;
                return Ok(leftover);
            }
        }
    };

    if !accepted {
        write_json_response(stream, 403, "Forbidden", r#"{"error":"declined"}"#).await?;
        return Ok(leftover);
    }

    let session_id = Uuid::new_v4().to_string();
    let mut tokens = HashMap::with_capacity(items.len());
    for item in &items {
        tokens.insert(item.id.clone(), Uuid::new_v4().simple().to_string());
    }

    let has_files = items.iter().any(|i| !i.is_text);
    let temp_dir = if has_files {
        let root = shared.config.read().await.temp_root.clone();
        let dir = PathBuf::from(root).join(&session_id);
        if let Err(e) = fs::create_dir_all(&dir).await {
            let err_json =
                serde_json::json!({"error":"storage_error","message":e.to_string()}).to_string();
            write_json_response(stream, 500, "Internal Server Error", &err_json).await?;
            return Ok(leftover);
        }
        Some(dir)
    } else {
        None
    };

    let session = ActiveSession {
        session_id: session_id.clone(),
        peer: sender,
        items,
        tokens: tokens.clone(),
        item_map,
        temp_dir,
        started_at: Instant::now(),
        last_emit: Instant::now() - Duration::from_secs(1),
        cancelled: false,
        completed_files: 0,
        completed_bytes: 0,
        in_flight_bytes: HashMap::new(),
        current_file_name: None,
        received_texts: Vec::new(),
        saved_temp_items: Vec::new(),
    };
    push_event(session.build_progress("transferring", None));
    *shared.active_session.lock().await = Some(session);

    let ok_json = serde_json::json!({
        "sessionId": session_id,
        "files": tokens,
    })
    .to_string();
    write_json_response(stream, 200, "OK", &ok_json).await?;
    Ok(leftover)
}

async fn handle_upload(
    stream: &mut tokio_rustls::server::TlsStream<tokio::net::TcpStream>,
    head: ParsedHttpHead,
    shared: &Arc<ServerShared>,
) -> Result<Vec<u8>, ()> {
    let session_id = head.query.get("sessionId").cloned().unwrap_or_default();
    let file_id = head.query.get("fileId").cloned().unwrap_or_default();
    let token = head.query.get("token").cloned().unwrap_or_default();

    let (item, temp_dir) = {
        let mut active = shared.active_session.lock().await;
        let Some(sess) = active.as_mut() else {
            write_json_response(stream, 403, "Forbidden", r#"{"error":"invalid_session"}"#)
                .await?;
            return Err(());
        };
        if sess.cancelled || sess.session_id != session_id {
            write_json_response(stream, 403, "Forbidden", r#"{"error":"invalid_session"}"#)
                .await?;
            return Err(());
        }
        let expected_token = sess.tokens.get(&file_id).cloned();
        let item = sess.item_map.get(&file_id).cloned();
        let (Some(exp), Some(item)) = (expected_token, item) else {
            write_json_response(stream, 403, "Forbidden", r#"{"error":"invalid_token"}"#).await?;
            return Err(());
        };
        if !constant_time_eq(&exp, &token) {
            write_json_response(stream, 403, "Forbidden", r#"{"error":"invalid_token"}"#).await?;
            return Err(());
        }
        sess.tokens.remove(&file_id);
        sess.current_file_name = Some(item.file_name.clone());
        sess.in_flight_bytes.insert(file_id.clone(), 0);
        (item, sess.temp_dir.clone())
    };

    let expected_sha256 = head
        .headers
        .get("x-yunconnect-sha256")
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty());

    let part_path = if !item.is_text {
        let dir = match temp_dir {
            Some(d) => d,
            None => {
                let root = shared.config.read().await.temp_root.clone();
                let d = PathBuf::from(root).join(&session_id);
                let _ = fs::create_dir_all(&d).await;
                d
            }
        };
        Some(dir.join(format!("{}.part", sanitize_file_name(&file_id))))
    } else {
        None
    };

    let mut file_writer: Option<BufWriter<File>> = match &part_path {
        Some(p) => match File::create(p).await {
            Ok(f) => Some(BufWriter::with_capacity(IO_CHUNK_SIZE, f)),
            Err(e) => {
                let msg = format!("Create temp file failed: {e}");
                fail_session(shared, &file_id, part_path.as_ref(), &msg).await;
                write_json_response(stream, 500, "Internal Server Error", r#"{"error":"io"}"#)
                    .await?;
                return Err(());
            }
        },
        None => None,
    };

    let mut text_buf: Option<Vec<u8>> = if item.is_text {
        Some(Vec::with_capacity(item.size as usize))
    } else {
        None
    };
    let mut hasher = expected_sha256
        .as_ref()
        .map(|_| Sha256Context::new(&SHA256));
    let mut received: u64 = 0;

    let mut next_leftover = Vec::new();
    let stream_res: Result<(), String> = async {
        if head.is_chunked {
            let mut reader = ChunkedBodyReader::new(head.leftover.clone());
            loop {
                let chunk_opt = tokio::time::timeout(UPLOAD_IDLE_TIMEOUT, reader.next_chunk(stream))
                    .await
                    .map_err(|_| "Upload timed out".to_string())??;
                let Some(chunk) = chunk_opt else { break };
                process_upload_chunk(
                    &chunk,
                    &item,
                    &file_id,
                    shared,
                    &mut received,
                    &mut text_buf,
                    &mut file_writer,
                    &mut hasher,
                )
                .await?;
            }
            next_leftover = reader.into_leftover();
        } else {
            let expected_len = head
                .content_length
                .ok_or_else(|| "Missing Content-Length header".to_string())?;
            if expected_len != item.size {
                return Err(format!(
                    "Size mismatch ({expected_len} vs declared {})",
                    item.size
                ));
            }
            let take_init = head.leftover.len().min(expected_len as usize);
            if take_init > 0 {
                process_upload_chunk(
                    &head.leftover[..take_init],
                    &item,
                    &file_id,
                    shared,
                    &mut received,
                    &mut text_buf,
                    &mut file_writer,
                    &mut hasher,
                )
                .await?;
            }
            next_leftover = head.leftover[take_init..].to_vec();

            let mut buf = vec![0u8; 256 * 1024];
            while received < expected_len {
                let rem = (expected_len - received) as usize;
                let max_read = rem.min(buf.len());
                let n = tokio::time::timeout(UPLOAD_IDLE_TIMEOUT, stream.read(&mut buf[..max_read]))
                    .await
                    .map_err(|_| "Upload timed out".to_string())?
                    .map_err(|e| format!("Upload read error: {e}"))?;
                if n == 0 {
                    return Err("Unexpected EOF mid-upload".to_string());
                }
                process_upload_chunk(
                    &buf[..n],
                    &item,
                    &file_id,
                    shared,
                    &mut received,
                    &mut text_buf,
                    &mut file_writer,
                    &mut hasher,
                )
                .await?;
            }
        }
        Ok(())
    }
    .await;

    if let Some(mut w) = file_writer.take() {
        if stream_res.is_ok() {
            let _ = w.flush().await;
        }
    }

    if let Err(err_msg) = stream_res {
        if let Some(p) = &part_path {
            let _ = fs::remove_file(p).await;
        }
        if err_msg == "cancelled" {
            write_json_response(stream, 409, "Conflict", r#"{"error":"cancelled"}"#).await?;
            return Ok(next_leftover);
        }
        fail_session(shared, &file_id, part_path.as_ref(), &err_msg).await;
        let json = serde_json::json!({"error":"integrity_mismatch","message":err_msg}).to_string();
        write_json_response(stream, 400, "Bad Request", &json).await?;
        return Err(());
    }

    if received != item.size {
        let msg = format!("Received {received} != declared {}", item.size);
        fail_session(shared, &file_id, part_path.as_ref(), &msg).await;
        write_json_response(stream, 400, "Bad Request", r#"{"error":"size_mismatch"}"#).await?;
        return Err(());
    }

    let actual_hash = hasher.map(|ctx| {
        let digest = ctx.finish();
        digest
            .as_ref()
            .iter()
            .map(|b| format!("{:02x}", b))
            .collect::<String>()
    });

    if let (Some(exp), Some(act)) = (&expected_sha256, &actual_hash) {
        if exp != act {
            let msg = format!("SHA-256 mismatch for {}", item.file_name);
            fail_session(shared, &file_id, part_path.as_ref(), &msg).await;
            write_json_response(
                stream,
                400,
                "Bad Request",
                r#"{"error":"integrity_mismatch"}"#,
            )
            .await?;
            return Err(());
        }
    }

    {
        let mut active = shared.active_session.lock().await;
        if let Some(sess) = active.as_mut() {
            sess.in_flight_bytes.remove(&file_id);
            sess.completed_bytes = sess.completed_bytes.saturating_add(received);
            sess.completed_files += 1;
            if let Some(bytes) = text_buf.take() {
                let text = String::from_utf8_lossy(&bytes).to_string();
                sess.received_texts.push(text.clone());
                sess.saved_temp_items.push(SavedTempItem {
                    id: item.id.clone(),
                    file_name: item.file_name.clone(),
                    relative_path: item.relative_path.clone(),
                    mime_type: item.mime_type.clone(),
                    size: received,
                    temp_path: None,
                    text_content: Some(text),
                });
            } else if let Some(p) = &part_path {
                sess.saved_temp_items.push(SavedTempItem {
                    id: item.id.clone(),
                    file_name: item.file_name.clone(),
                    relative_path: item.relative_path.clone(),
                    mime_type: item.mime_type.clone(),
                    size: received,
                    temp_path: Some(p.to_string_lossy().to_string()),
                    text_content: None,
                });
            }

            if sess.completed_files >= sess.items.len() {
                let finished = active.take().unwrap();
                push_event(finished.build_progress("completed", None));
            } else {
                push_event(sess.build_progress("transferring", None));
            }
        }
    }

    let ok_json = match actual_hash {
        Some(sha) => serde_json::json!({"status": "ok", "sha256": sha}).to_string(),
        None => r#"{"status":"ok"}"#.to_string(),
    };
    write_json_response(stream, 200, "OK", &ok_json).await?;
    Ok(next_leftover)
}

#[allow(clippy::too_many_arguments)]
async fn process_upload_chunk(
    chunk: &[u8],
    item: &ItemSummary,
    file_id: &str,
    shared: &Arc<ServerShared>,
    received: &mut u64,
    text_buf: &mut Option<Vec<u8>>,
    file_writer: &mut Option<BufWriter<File>>,
    hasher: &mut Option<Sha256Context>,
) -> Result<(), String> {
    *received = received.saturating_add(chunk.len() as u64);
    if *received > item.size {
        return Err(format!("File {} exceeds declared size {}", item.file_name, item.size));
    }
    if let Some(buf) = text_buf.as_mut() {
        buf.extend_from_slice(chunk);
    } else if let Some(writer) = file_writer.as_mut() {
        writer
            .write_all(chunk)
            .await
            .map_err(|e| format!("Write error: {e}"))?;
    }
    if let Some(h) = hasher.as_mut() {
        h.update(chunk);
    }

    let mut active = shared.active_session.lock().await;
    let Some(sess) = active.as_mut() else {
        return Err("cancelled".to_string());
    };
    if sess.cancelled {
        return Err("cancelled".to_string());
    }
    sess.in_flight_bytes.insert(file_id.to_string(), *received);
    if sess.last_emit.elapsed() >= Duration::from_millis(120) {
        sess.last_emit = Instant::now();
        push_event(sess.build_progress("transferring", None));
    }
    Ok(())
}

async fn fail_session(
    shared: &Arc<ServerShared>,
    file_id: &str,
    part_path: Option<&PathBuf>,
    error_message: &str,
) {
    if let Some(p) = part_path {
        let _ = fs::remove_file(p).await;
    }
    let mut active = shared.active_session.lock().await;
    if let Some(mut sess) = active.take() {
        sess.in_flight_bytes.remove(file_id);
        sess.cancelled = true;
        push_event(sess.build_progress("failed", Some(error_message.to_string())));
        if let Some(dir) = sess.temp_dir.take() {
            let _ = fs::remove_dir_all(dir).await;
        }
    }
}

async fn write_json_response<W: AsyncWrite + Unpin>(
    stream: &mut W,
    status: u16,
    reason: &str,
    json_body: &str,
) -> Result<(), ()> {
    let header = format!(
        "HTTP/1.1 {status} {reason}\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: {}\r\nConnection: keep-alive\r\n\r\n",
        json_body.len()
    );
    stream.write_all(header.as_bytes()).await.map_err(|_| ())?;
    stream.write_all(json_body.as_bytes()).await.map_err(|_| ())?;
    stream.flush().await.map_err(|_| ())?;
    Ok(())
}

/// Đọc prefix leftover trước rồi mới đọc tiếp từ stream (hỗ trợ HTTP/1.1 pipeline Keep-Alive).
struct PrefixReader<'a, S> {
    prefix: &'a mut Vec<u8>,
    inner: &'a mut S,
}

impl<'a, S: tokio::io::AsyncRead + Unpin> tokio::io::AsyncRead for PrefixReader<'a, S> {
    fn poll_read(
        mut self: std::pin::Pin<&mut Self>,
        cx: &mut std::task::Context<'_>,
        buf: &mut tokio::io::ReadBuf<'_>,
    ) -> std::task::Poll<std::io::Result<()>> {
        if !self.prefix.is_empty() {
            let n = self.prefix.len().min(buf.remaining());
            buf.put_slice(&self.prefix[..n]);
            self.prefix.drain(..n);
            return std::task::Poll::Ready(Ok(()));
        }
        std::pin::Pin::new(&mut *self.inner).poll_read(cx, buf)
    }
}
