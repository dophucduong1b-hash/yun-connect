use crate::events::{push_event, CoreEvent, ItemSummary, PeerSummary};
use crate::http_utils::{find_double_crlf, ChunkedBodyReader};
use crate::tls::{build_pinned_client_config, tune_tcp_stream};
use once_cell::sync::Lazy;
use ring::digest::{Context as Sha256Context, SHA256};
use rustls::pki_types::ServerName;
use serde::Deserialize;
use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex as StdMutex};
use std::time::{Duration, Instant};
use tokio::fs::File;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWriteExt, BufReader};
use tokio::net::TcpStream;
use tokio::sync::Mutex;
use tokio_rustls::TlsConnector;

const CONNECT_TIMEOUT: Duration = Duration::from_secs(5);
const APPROVAL_TIMEOUT: Duration = Duration::from_secs(65);
const UPLOAD_IDLE_TIMEOUT: Duration = Duration::from_secs(30);
const INLINE_HASH_THRESHOLD_BYTES: u64 = 8 * 1024 * 1024;
const STREAM_CHUNK_SIZE: usize = 2 * 1024 * 1024; // 2 MB chunk
const MAX_CONCURRENT_UPLOADS: usize = 4;

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SendJobInput {
    pub self_info: PeerSummary,
    pub target: PeerSummary,
    pub items: Vec<SendJobItem>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SendJobItem {
    pub metadata: ItemSummary,
    #[serde(default)]
    pub local_path: Option<String>,
    #[serde(default)]
    pub text_content: Option<String>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
struct PrepareResponseJson {
    session_id: String,
    files: HashMap<String, String>,
}

static ACTIVE_CANCEL: Lazy<StdMutex<Option<Arc<AtomicBool>>>> =
    Lazy::new(|| StdMutex::new(None));

pub fn cancel_active_send() {
    if let Ok(guard) = ACTIVE_CANCEL.lock() {
        if let Some(flag) = guard.as_ref() {
            flag.store(true, Ordering::SeqCst);
        }
    }
}

pub fn spawn_send_job(rt: &tokio::runtime::Handle, input: SendJobInput) -> String {
    let cancel_flag = Arc::new(AtomicBool::new(false));
    if let Ok(mut guard) = ACTIVE_CANCEL.lock() {
        *guard = Some(Arc::clone(&cancel_flag));
    }

    let job_id = uuid::Uuid::new_v4().to_string();
    let job_id_ret = job_id.clone();

    rt.spawn(async move {
        let _ = execute_send_job(input, cancel_flag).await;
        if let Ok(mut guard) = ACTIVE_CANCEL.lock() {
            *guard = None;
        }
    });

    job_id_ret
}

#[cfg(test)]
pub async fn execute_send_job_for_test(input: SendJobInput) -> bool {
    let cancel_flag = Arc::new(AtomicBool::new(false));
    execute_send_job(input, cancel_flag).await.is_ok()
}

async fn execute_send_job(
    input: SendJobInput,
    cancel_flag: Arc<AtomicBool>,
) -> Result<(), ()> {
    let target_ip = match input.target.ip.clone() {
        Some(ip) if !ip.trim().is_empty() => ip,
        _ => {
            emit_send_state(
                "",
                &input.target,
                &input.items,
                "failed",
                0,
                0,
                0.0,
                None,
                Some("Target device has no IP address".to_string()),
            );
            return Err(());
        }
    };

    let metadata_list: Vec<ItemSummary> = input.items.iter().map(|i| i.metadata.clone()).collect();
    let total_bytes: u64 = metadata_list.iter().map(|i| i.size).sum();

    emit_send_state(
        "",
        &input.target,
        &input.items,
        "waiting_approval",
        0,
        0,
        0.0,
        None,
        None,
    );

    let tls_config = build_pinned_client_config(&input.target.fingerprint);
    let connector = TlsConnector::from(tls_config);

    let mut prep_conn = match connect_tls(&target_ip, input.target.port, &connector).await {
        Ok(c) => c,
        Err(e) => {
            let status = if cancel_flag.load(Ordering::SeqCst) {
                "cancelled"
            } else {
                "failed"
            };
            emit_send_state(
                "",
                &input.target,
                &input.items,
                status,
                0,
                0,
                0.0,
                None,
                Some(e),
            );
            return Err(());
        }
    };

    let files_map: HashMap<&str, &ItemSummary> = input
        .items
        .iter()
        .map(|i| (i.metadata.id.as_str(), &i.metadata))
        .collect();
    let prep_body = serde_json::json!({
        "info": input.self_info,
        "files": files_map,
    })
    .to_string();

    let prep_resp = send_prepare_request(
        &mut prep_conn,
        &target_ip,
        input.target.port,
        &prep_body,
        &cancel_flag,
    )
    .await;

    let prep = match prep_resp {
        Ok(p) => p,
        Err((status, msg)) => {
            emit_send_state(
                "",
                &input.target,
                &input.items,
                &status,
                0,
                0,
                0.0,
                None,
                Some(msg),
            );
            return Err(());
        }
    };

    if cancel_flag.load(Ordering::SeqCst) {
        notify_cancel(&target_ip, input.target.port, &prep.session_id, &connector).await;
        emit_send_state(
            &prep.session_id,
            &input.target,
            &input.items,
            "cancelled",
            0,
            0,
            0.0,
            None,
            None,
        );
        return Err(());
    }

    let started_at = Instant::now();
    let shared_progress = Arc::new(Mutex::new(SendProgressAcc {
        session_id: prep.session_id.clone(),
        completed_files: 0,
        completed_bytes: 0,
        in_flight: HashMap::new(),
        last_emit: Instant::now() - Duration::from_secs(1),
        current_file_name: None,
    }));

    emit_send_state(
        &prep.session_id,
        &input.target,
        &input.items,
        "transferring",
        0,
        0,
        0.0,
        input.items.first().map(|i| i.metadata.file_name.clone()),
        None,
    );

    let queue_items: Vec<(SendJobItem, String)> = input
        .items
        .iter()
        .filter_map(|item| {
            prep.files
                .get(&item.metadata.id)
                .cloned()
                .map(|tok| (item.clone(), tok))
        })
        .collect();

    let next_idx = Arc::new(Mutex::new(0usize));
    let first_error: Arc<Mutex<Option<(String, String)>>> = Arc::new(Mutex::new(None));
    let worker_count = MAX_CONCURRENT_UPLOADS.min(queue_items.len().max(1));
    let mut first_conn = Some(prep_conn);

    let mut handles = Vec::with_capacity(worker_count);
    for _worker_i in 0..worker_count {
        // Công nhân 0 tái sử dụng luôn kết nối TLS Keep-Alive của prepare-upload (0ms bắt tay!).
        let initial_conn = first_conn.take();
        let queue_c = queue_items.clone();
        let idx_c = Arc::clone(&next_idx);
        let err_c = Arc::clone(&first_error);
        let cancel_c = Arc::clone(&cancel_flag);
        let prog_c = Arc::clone(&shared_progress);
        let connector_c = connector.clone();
        let target_c = input.target.clone();
        let items_c = input.items.clone();
        let target_ip_c = target_ip.clone();
        let session_id_c = prep.session_id.clone();

        handles.push(tokio::spawn(async move {
            let mut reusable_conn = initial_conn;
            loop {
                if cancel_c.load(Ordering::SeqCst) || err_c.lock().await.is_some() {
                    break;
                }
                let item_pair = {
                    let mut guard = idx_c.lock().await;
                    if *guard >= queue_c.len() {
                        None
                    } else {
                        let out = queue_c[*guard].clone();
                        *guard += 1;
                        Some(out)
                    }
                };
                let Some((item, token)) = item_pair else { break };

                if reusable_conn.is_none() {
                    match connect_tls(&target_ip_c, target_c.port, &connector_c).await {
                        Ok(c) => reusable_conn = Some(c),
                        Err(msg) => {
                            let mut eg = err_c.lock().await;
                            if eg.is_none() {
                                *eg = Some(("failed".to_string(), msg));
                            }
                            break;
                        }
                    }
                }

                let conn = reusable_conn.as_mut().unwrap();
                let res = upload_single_item(
                    conn,
                    &target_ip_c,
                    target_c.port,
                    &session_id_c,
                    &token,
                    &item,
                    &cancel_c,
                    &prog_c,
                    &target_c,
                    &items_c,
                    started_at,
                )
                .await;

                match res {
                    Ok(()) => {
                        let mut p = prog_c.lock().await;
                        p.in_flight.remove(&item.metadata.id);
                        p.completed_files += 1;
                        p.completed_bytes = p.completed_bytes.saturating_add(item.metadata.size);
                        p.current_file_name = Some(item.metadata.file_name.clone());
                        p.emit_if_due(&target_c, &items_c, started_at, true);
                    }
                    Err(err_msg) => {
                        let _ = reusable_conn.take();
                        let mut p = prog_c.lock().await;
                        p.in_flight.remove(&item.metadata.id);
                        let mut eg = err_c.lock().await;
                        if eg.is_none() {
                            let st = if cancel_c.load(Ordering::SeqCst) || err_msg == "cancelled" {
                                "cancelled"
                            } else {
                                "failed"
                            };
                            *eg = Some((st.to_string(), err_msg));
                        }
                        break;
                    }
                }
            }
        }));
    }

    for h in handles {
        let _ = h.await;
    }

    if cancel_flag.load(Ordering::SeqCst) {
        notify_cancel(&target_ip, input.target.port, &prep.session_id, &connector).await;
        emit_send_state(
            &prep.session_id,
            &input.target,
            &input.items,
            "cancelled",
            0,
            0,
            0.0,
            None,
            None,
        );
        return Err(());
    }

    if let Some((status, msg)) = first_error.lock().await.clone() {
        emit_send_state(
            &prep.session_id,
            &input.target,
            &input.items,
            &status,
            0,
            0,
            0.0,
            None,
            Some(msg),
        );
        return Err(());
    }

    let elapsed = started_at.elapsed().as_secs_f64();
    let final_speed = if elapsed > 0.05 {
        (total_bytes as f64) / elapsed
    } else {
        0.0
    };
    emit_send_state(
        &prep.session_id,
        &input.target,
        &input.items,
        "completed",
        input.items.len(),
        total_bytes,
        final_speed,
        None,
        None,
    );
    Ok(())
}

struct SendProgressAcc {
    session_id: String,
    completed_files: usize,
    completed_bytes: u64,
    in_flight: HashMap<String, u64>,
    last_emit: Instant,
    current_file_name: Option<String>,
}

impl SendProgressAcc {
    fn emit_if_due(
        &mut self,
        target: &PeerSummary,
        items: &[SendJobItem],
        started_at: Instant,
        force: bool,
    ) {
        if !force && self.last_emit.elapsed() < Duration::from_millis(120) {
            return;
        }
        self.last_emit = Instant::now();
        let in_flight_sum: u64 = self.in_flight.values().sum();
        let transferred = self.completed_bytes.saturating_add(in_flight_sum);
        let elapsed = started_at.elapsed().as_secs_f64();
        let speed = if elapsed > 0.05 {
            (transferred as f64) / elapsed
        } else {
            0.0
        };
        emit_send_state(
            &self.session_id,
            target,
            items,
            "transferring",
            self.completed_files,
            transferred,
            speed,
            self.current_file_name.clone(),
            None,
        );
    }
}

#[allow(clippy::too_many_arguments)]
fn emit_send_state(
    session_id: &str,
    target: &PeerSummary,
    items: &[SendJobItem],
    status: &str,
    completed_files: usize,
    transferred_bytes: u64,
    bytes_per_second: f64,
    current_file_name: Option<String>,
    error_message: Option<String>,
) {
    let summaries: Vec<ItemSummary> = items.iter().map(|i| i.metadata.clone()).collect();
    let total_bytes: u64 = summaries.iter().map(|i| i.size).sum();
    push_event(CoreEvent::TransferProgress {
        session_id: session_id.to_string(),
        direction: "send".to_string(),
        source: "yunconnect".to_string(),
        peer: target.clone(),
        status: status.to_string(),
        items: summaries,
        current_file_name,
        completed_files,
        total_files: items.len(),
        transferred_bytes,
        total_bytes,
        bytes_per_second,
        received_texts: Vec::new(),
        saved_temp_items: Vec::new(),
        error_message,
    });
}

async fn connect_tls(
    ip: &str,
    port: u16,
    connector: &TlsConnector,
) -> Result<tokio_rustls::client::TlsStream<TcpStream>, String> {
    let tcp = tokio::time::timeout(CONNECT_TIMEOUT, TcpStream::connect((ip, port)))
        .await
        .map_err(|_| "Connection timed out".to_string())?
        .map_err(|e| format!("Cannot connect to receiver: {e}"))?;
    if let Ok(std_ref) = tcp.into_std() {
        tune_tcp_stream(&std_ref);
        let tuned = TcpStream::from_std(std_ref).map_err(|e| e.to_string())?;
        let server_name = ServerName::try_from(ip.to_string())
            .unwrap_or_else(|_| ServerName::try_from("localhost").unwrap());
        tokio::time::timeout(CONNECT_TIMEOUT, connector.connect(server_name, tuned))
            .await
            .map_err(|_| "TLS handshake timed out".to_string())?
            .map_err(|e| format!("TLS error: {e}"))
    } else {
        Err("Failed to configure TCP socket".to_string())
    }
}

async fn send_prepare_request(
    conn: &mut tokio_rustls::client::TlsStream<TcpStream>,
    host: &str,
    port: u16,
    body_json: &str,
    cancel_flag: &AtomicBool,
) -> Result<PrepareResponseJson, (String, String)> {
    let req_head = format!(
        "POST /api/v1/prepare-upload HTTP/1.1\r\nHost: {host}:{port}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: keep-alive\r\n\r\n",
        body_json.len()
    );
    conn.write_all(req_head.as_bytes())
        .await
        .map_err(|e| ("failed".to_string(), e.to_string()))?;
    conn.write_all(body_json.as_bytes())
        .await
        .map_err(|e| ("failed".to_string(), e.to_string()))?;
    conn.flush()
        .await
        .map_err(|e| ("failed".to_string(), e.to_string()))?;

    let (status, resp_body) = tokio::time::timeout(APPROVAL_TIMEOUT, read_http_response(conn))
        .await
        .map_err(|_| ("failed".to_string(), "Approval timed out".to_string()))?
        .map_err(|e| ("failed".to_string(), e))?;

    if cancel_flag.load(Ordering::SeqCst) {
        return Err(("cancelled".to_string(), "Cancelled".to_string()));
    }

    match status {
        200 => serde_json::from_slice::<PrepareResponseJson>(&resp_body)
            .map_err(|e| ("failed".to_string(), format!("Invalid prepare response: {e}"))),
        403 => Err(("declined".to_string(), "Transfer declined".to_string())),
        409 => Err(("failed".to_string(), "Receiver is busy".to_string())),
        408 => Err(("failed".to_string(), "Receiver did not respond".to_string())),
        code => Err((
            "failed".to_string(),
            format!(
                "prepare-upload failed ({code}): {}",
                String::from_utf8_lossy(&resp_body)
            ),
        )),
    }
}

#[allow(clippy::too_many_arguments)]
async fn upload_single_item(
    conn: &mut tokio_rustls::client::TlsStream<TcpStream>,
    host: &str,
    port: u16,
    session_id: &str,
    token: &str,
    item: &SendJobItem,
    cancel_flag: &AtomicBool,
    prog_acc: &Arc<Mutex<SendProgressAcc>>,
    target: &PeerSummary,
    all_items: &[SendJobItem],
    started_at: Instant,
) -> Result<(), String> {
    let mut text_bytes: Option<Vec<u8>> = None;
    let (content_len, sha_hex) = if let Some(text) = &item.text_content {
        let bytes = text.as_bytes().to_vec();
        let len = bytes.len() as u64;
        let sha = sha256_bytes(&bytes);
        text_bytes = Some(bytes);
        (len, Some(sha))
    } else {
        let path = item
            .local_path
            .as_deref()
            .ok_or_else(|| "Missing local path".to_string())?;
        let meta = tokio::fs::metadata(path)
            .await
            .map_err(|e| format!("Stat error: {e}"))?;
        let len = meta.len();
        let sha = if len <= INLINE_HASH_THRESHOLD_BYTES {
            Some(sha256_file(path).await?)
        } else {
            None
        };
        (len, sha)
    };

    let enc_sid = percent_encoding::utf8_percent_encode(session_id, percent_encoding::NON_ALPHANUMERIC);
    let enc_fid = percent_encoding::utf8_percent_encode(&item.metadata.id, percent_encoding::NON_ALPHANUMERIC);
    let enc_tok = percent_encoding::utf8_percent_encode(token, percent_encoding::NON_ALPHANUMERIC);

    let mut req_head = format!(
        "POST /api/v1/upload?sessionId={enc_sid}&fileId={enc_fid}&token={enc_tok} HTTP/1.1\r\nHost: {host}:{port}\r\nContent-Type: application/octet-stream\r\nContent-Length: {content_len}\r\nConnection: keep-alive\r\n"
    );
    if let Some(sha) = sha_hex {
        req_head.push_str(&format!("x-yunconnect-sha256: {sha}\r\n"));
    }
    req_head.push_str("\r\n");

    conn.write_all(req_head.as_bytes())
        .await
        .map_err(|e| e.to_string())?;

    if let Some(bytes) = text_bytes {
        conn.write_all(&bytes).await.map_err(|e| e.to_string())?;
        let mut p = prog_acc.lock().await;
        p.in_flight.insert(item.metadata.id.clone(), bytes.len() as u64);
        p.current_file_name = Some(item.metadata.file_name.clone());
        p.emit_if_due(target, all_items, started_at, false);
    } else {
        let path = item.local_path.as_deref().unwrap();
        let file = File::open(path).await.map_err(|e| e.to_string())?;
        let mut reader = BufReader::with_capacity(STREAM_CHUNK_SIZE, file);
        let mut buf = vec![0u8; STREAM_CHUNK_SIZE];
        let mut sent_for_file: u64 = 0;

        loop {
            if cancel_flag.load(Ordering::SeqCst) {
                return Err("cancelled".to_string());
            }
            let n = reader.read(&mut buf).await.map_err(|e| e.to_string())?;
            if n == 0 {
                break;
            }
            tokio::time::timeout(UPLOAD_IDLE_TIMEOUT, conn.write_all(&buf[..n]))
                .await
                .map_err(|_| "Upload write timed out".to_string())?
                .map_err(|e| e.to_string())?;
            sent_for_file = sent_for_file.saturating_add(n as u64);

            let mut p = prog_acc.lock().await;
            p.in_flight.insert(item.metadata.id.clone(), sent_for_file);
            p.current_file_name = Some(item.metadata.file_name.clone());
            p.emit_if_due(target, all_items, started_at, false);
        }
    }

    conn.flush().await.map_err(|e| e.to_string())?;

    let (status, resp_body) = tokio::time::timeout(UPLOAD_IDLE_TIMEOUT, read_http_response(conn))
        .await
        .map_err(|_| "Upload response timed out".to_string())??;

    if status == 409 {
        return Err("cancelled".to_string());
    }
    if status != 200 {
        return Err(format!(
            "Upload {} failed ({status}): {}",
            item.metadata.file_name,
            String::from_utf8_lossy(&resp_body)
        ));
    }
    Ok(())
}

async fn notify_cancel(ip: &str, port: u16, session_id: &str, connector: &TlsConnector) {
    if let Ok(mut conn) = connect_tls(ip, port, connector).await {
        let enc_sid =
            percent_encoding::utf8_percent_encode(session_id, percent_encoding::NON_ALPHANUMERIC);
        let req = format!(
            "POST /api/v1/cancel?sessionId={enc_sid} HTTP/1.1\r\nHost: {ip}:{port}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        );
        let _ = conn.write_all(req.as_bytes()).await;
        let _ = conn.flush().await;
    }
}

async fn read_http_response<S: AsyncRead + Unpin>(stream: &mut S) -> Result<(u16, Vec<u8>), String> {
    let mut buf = Vec::with_capacity(4096);
    let mut temp = [0u8; 4096];

    let head_end = loop {
        if let Some(pos) = find_double_crlf(&buf) {
            break pos;
        }
        if buf.len() > 64 * 1024 {
            return Err("Response header too large".to_string());
        }
        let n = stream.read(&mut temp).await.map_err(|e| e.to_string())?;
        if n == 0 {
            return Err("Unexpected EOF reading response headers".to_string());
        }
        buf.extend_from_slice(&temp[..n]);
    };

    let head_str = std::str::from_utf8(&buf[..head_end]).map_err(|_| "Invalid HTTP response".to_string())?;
    let mut lines = head_str.split("\r\n");
    let status_line = lines.next().ok_or_else(|| "Empty status line".to_string())?;
    let status_code = status_line
        .split_whitespace()
        .nth(1)
        .and_then(|s| s.parse::<u16>().ok())
        .ok_or_else(|| "Invalid HTTP status code".to_string())?;

    let mut content_length: Option<usize> = None;
    let mut is_chunked = false;
    for line in lines {
        if let Some((k, v)) = line.split_once(':') {
            if k.trim().eq_ignore_ascii_case("content-length") {
                content_length = v.trim().parse::<usize>().ok();
            } else if k.trim().eq_ignore_ascii_case("transfer-encoding")
                && v.to_ascii_lowercase().contains("chunked")
            {
                is_chunked = true;
            }
        }
    }

    let leftover = buf[head_end + 4..].to_vec();
    if is_chunked {
        let mut reader = ChunkedBodyReader::new(leftover);
        let mut out = Vec::new();
        while let Some(chunk) = reader.next_chunk(stream).await? {
            if out.len() + chunk.len() > 64 * 1024 {
                break;
            }
            out.extend_from_slice(&chunk);
        }
        return Ok((status_code, out));
    }

    let len = content_length.unwrap_or(0).min(64 * 1024);
    let mut out = leftover;
    out.truncate(len);
    while out.len() < len {
        let mut chunk = vec![0u8; len - out.len()];
        let n = stream.read(&mut chunk).await.map_err(|e| e.to_string())?;
        if n == 0 {
            break;
        }
        out.extend_from_slice(&chunk[..n]);
    }
    Ok((status_code, out))
}

fn sha256_bytes(bytes: &[u8]) -> String {
    let mut ctx = Sha256Context::new(&SHA256);
    ctx.update(bytes);
    let digest = ctx.finish();
    digest.as_ref().iter().map(|b| format!("{:02x}", b)).collect()
}

async fn sha256_file(path: &str) -> Result<String, String> {
    let file = File::open(path).await.map_err(|e| e.to_string())?;
    let mut reader = BufReader::with_capacity(512 * 1024, file);
    let mut ctx = Sha256Context::new(&SHA256);
    let mut buf = vec![0u8; 512 * 1024];
    loop {
        let n = reader.read(&mut buf).await.map_err(|e| e.to_string())?;
        if n == 0 {
            break;
        }
        ctx.update(&buf[..n]);
    }
    let digest = ctx.finish();
    Ok(digest.as_ref().iter().map(|b| format!("{:02x}", b)).collect())
}
