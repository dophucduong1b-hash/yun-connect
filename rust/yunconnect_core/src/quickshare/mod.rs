pub mod proto;
pub mod ukey2;

use crate::events::{
    push_event, register_pending_approval, remove_pending_approval, CoreEvent, ItemSummary,
    PeerSummary, SavedTempItem,
};
use crate::http_utils::sanitize_file_name;
use crate::tls::tune_tcp_stream;
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine as _};
use mdns_sd::{ServiceDaemon, ServiceInfo};
use once_cell::sync::Lazy;
use prost::Message;
use proto::{
    offline_frame_type, sharing_frame_type, KeepAliveFrame, OfflineConnectionResponseFrame,
    OfflineFrame, OfflineV1Frame, PairedKeyResultFrame, SharingConnectionResponseFrame,
    SharingFrame, SharingV1Frame,
};
use rand::RngCore;
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::{Arc, Mutex as StdMutex};
use std::time::{Duration, Instant};
use tokio::fs::{self, File};
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt, BufWriter};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::{oneshot, RwLock};
use ukey2::Ukey2ServerHandshake;
use uuid::Uuid;

const QUICKSHARE_MDNS_TYPE: &str = "_FC9F5ED42C8A._tcp.local.";

#[derive(Clone)]
pub struct QuickShareConfig {
    pub alias: String,
    pub device_type: String,
    pub temp_root: String,
    pub auto_accept: bool,
}

struct QuickShareHandle {
    port: u16,
    config: Arc<RwLock<QuickShareConfig>>,
    mdns: Option<ServiceDaemon>,
    shutdown_tx: Option<oneshot::Sender<()>>,
    task: tokio::task::JoinHandle<()>,
}

static QUICKSHARE_HANDLE: Lazy<StdMutex<Option<QuickShareHandle>>> =
    Lazy::new(|| StdMutex::new(None));

/// Khởi động bộ nhận Google/Android Quick Share qua mDNS + TCP LAN (`_FC9F5ED42C8A._tcp`).
pub async fn start_quickshare(
    rt: &tokio::runtime::Handle,
    cfg: QuickShareConfig,
) -> Result<u16, String> {
    stop_quickshare().await;

    let std_listener = std::net::TcpListener::bind(("0.0.0.0", 0))
        .map_err(|e| format!("Quick Share bind failed: {e}"))?;
    std_listener
        .set_nonblocking(true)
        .map_err(|e| format!("Quick Share set_nonblocking failed: {e}"))?;
    let listener = TcpListener::from_std(std_listener)
        .map_err(|e| format!("Quick Share listener failed: {e}"))?;
    let port = listener.local_addr().map_err(|e| e.to_string())?.port();

    let mdns = advertise_quickshare_mdns(port, &cfg.alias, &cfg.device_type).ok();

    let shared_cfg = Arc::new(RwLock::new(cfg));
    let cfg_c = Arc::clone(&shared_cfg);
    let (shutdown_tx, mut shutdown_rx) = oneshot::channel::<()>();

    let task = rt.spawn(async move {
        loop {
            tokio::select! {
                _ = &mut shutdown_rx => break,
                res = listener.accept() => {
                    let (tcp, peer_addr) = match res {
                        Ok(pair) => pair,
                        Err(_) => continue,
                    };
                    if let Ok(std_ref) = tcp.into_std() {
                        tune_tcp_stream(&std_ref);
                        if let Ok(mut stream) = TcpStream::from_std(std_ref) {
                            let c = Arc::clone(&cfg_c);
                            let ip = peer_addr.ip().to_string();
                            tokio::spawn(async move {
                                let _ = handle_quickshare_connection(&mut stream, &ip, &c).await;
                            });
                        }
                    }
                }
            }
        }
    });

    if let Ok(mut guard) = QUICKSHARE_HANDLE.lock() {
        *guard = Some(QuickShareHandle {
            port,
            config: shared_cfg,
            mdns,
            shutdown_tx: Some(shutdown_tx),
            task,
        });
    }
    Ok(port)
}

pub async fn stop_quickshare() {
    let prev = QUICKSHARE_HANDLE.lock().ok().and_then(|mut g| g.take());
    if let Some(mut handle) = prev {
        if let Some(mdns) = handle.mdns.take() {
            let _ = mdns.shutdown();
        }
        if let Some(tx) = handle.shutdown_tx.take() {
            let _ = tx.send(());
        }
        let _ = tokio::time::timeout(Duration::from_millis(300), &mut handle.task).await;
        handle.task.abort();
    }
}

pub fn update_quickshare_info(alias: String, auto_accept: bool) {
    let cfg = QUICKSHARE_HANDLE
        .lock()
        .ok()
        .and_then(|g| g.as_ref().map(|h| Arc::clone(&h.config)));
    if let Some(cfg) = cfg {
        if let Ok(mut w) = cfg.try_write() {
            if !alias.trim().is_empty() {
                w.alias = alias.trim().to_string();
            }
            w.auto_accept = auto_accept;
        }
    }
}

pub fn current_quickshare_port() -> Option<u16> {
    QUICKSHARE_HANDLE
        .lock()
        .ok()
        .and_then(|g| g.as_ref().map(|h| h.port))
}

fn advertise_quickshare_mdns(
    port: u16,
    alias: &str,
    device_type: &str,
) -> Result<ServiceDaemon, String> {
    let daemon = ServiceDaemon::new().map_err(|e| format!("mDNS daemon error: {e}"))?;

    // Instance name: 10 bytes [0x23, 4-byte endpoint_id, 0xFC, 0x9F, 0x5E, 0x00, 0x00] base64url.
    let mut endpoint_id = [0u8; 4];
    rand::rngs::OsRng.fill_bytes(&mut endpoint_id);
    let mut instance_raw = [0u8; 10];
    instance_raw[0] = 0x23;
    instance_raw[1..5].copy_from_slice(&endpoint_id);
    instance_raw[5] = 0xFC;
    instance_raw[6] = 0x9F;
    instance_raw[7] = 0x5E;
    let instance_name = URL_SAFE_NO_PAD.encode(instance_raw);

    let endpoint_info = encode_endpoint_info(alias, device_type);
    let n_txt = URL_SAFE_NO_PAD.encode(endpoint_info);
    let host_label = format!("yunconnect-{}.local.", hex_4(&endpoint_id));

    let mut properties = HashMap::new();
    properties.insert("n".to_string(), n_txt);

    let service_info = ServiceInfo::new(
        QUICKSHARE_MDNS_TYPE,
        &instance_name,
        &host_label,
        "",
        port,
        Some(properties),
    )
    .map_err(|e| format!("ServiceInfo error: {e}"))?
    .enable_addr_auto();

    daemon
        .register(service_info)
        .map_err(|e| format!("mDNS register error: {e}"))?;
    Ok(daemon)
}

/// Mã hóa khối `endpoint_info` chuẩn NearDrop/Quick Share:
/// Byte 0 flags (version=0, visible=0, deviceType), 32 byte ngẫu nhiên, độ dài tên, UTF-8 alias.
pub fn encode_endpoint_info(alias: &str, device_type: &str) -> Vec<u8> {
    let dev_code: u8 = match device_type {
        "mobile" => 1,
        "desktop" => 3,
        _ => 3,
    };
    let flags: u8 = (dev_code & 0x07) << 1;
    let mut name_bytes = alias.trim().as_bytes().to_vec();
    if name_bytes.is_empty() {
        name_bytes = b"YunConnect".to_vec();
    }
    if name_bytes.len() > 64 {
        name_bytes.truncate(64);
    }

    let mut out = Vec::with_capacity(1 + 32 + 1 + name_bytes.len());
    out.push(flags);
    let mut key_pad = [0u8; 32];
    rand::rngs::OsRng.fill_bytes(&mut key_pad);
    out.extend_from_slice(&key_pad);
    out.push(name_bytes.len() as u8);
    out.extend_from_slice(&name_bytes);
    out
}

/// Giải mã tên & loại thiết bị từ `endpoint_info` của Android gửi tới trong `ConnectionRequest`.
pub fn parse_endpoint_info(bytes: &[u8]) -> (String, String) {
    if bytes.is_empty() {
        return ("Android Device".to_string(), "mobile".to_string());
    }
    let dev_code = (bytes[0] >> 1) & 0x07;
    let dev_type = match dev_code {
        1 | 2 | 5 => "mobile",
        3 => "desktop",
        _ => "unknown",
    }
    .to_string();

    if bytes.len() > 34 && (bytes[0] & 0x10) == 0 {
        let len = bytes[33] as usize;
        let end = 34 + len;
        if end <= bytes.len() {
            let name = String::from_utf8_lossy(&bytes[34..end]).trim().to_string();
            if !name.is_empty() {
                return (name, dev_type);
            }
        }
    }
    ("Android Quick Share".to_string(), dev_type)
}

fn hex_4(b: &[u8; 4]) -> String {
    format!("{:02x}{:02x}{:02x}{:02x}", b[0], b[1], b[2], b[3])
}

/// Vòng đời một phiên nhận Quick Share trên TCP:
/// 1. `ConnectionRequest` -> 2. UKEY2 (`ClientInit`/`ServerInit`/`ClientFinished`) ->
/// 3. `ConnectionResponse` (Encrypted/Nearby) -> 4. `PairedKeyEncryption` & `PairedKeyResult` ->
/// 5. `IntroductionFrame` -> 6. Xin xác nhận + PIN 4 số -> 7. Nhận các `PayloadTransferFrame`.
pub async fn handle_quickshare_connection<S: AsyncRead + AsyncWrite + Unpin>(
    stream: &mut S,
    peer_ip: &str,
    cfg: &Arc<RwLock<QuickShareConfig>>,
) -> Result<(), String> {
    // Bước 1: Đọc OfflineFrame ConnectionRequest (unencrypted).
    let req_bytes = read_length_prefixed(stream).await?;
    let offline = OfflineFrame::decode(req_bytes.as_slice())
        .map_err(|e| format!("Invalid ConnectionRequest OfflineFrame: {e}"))?;
    let v1 = offline.v1.ok_or_else(|| "Missing OfflineV1Frame".to_string())?;
    let conn_req = v1
        .connection_request
        .ok_or_else(|| "Expected CONNECTION_REQUEST".to_string())?;

    let (peer_alias, peer_dev_type) = if let Some(info_bytes) = &conn_req.endpoint_info {
        parse_endpoint_info(info_bytes)
    } else if let Some(name) = &conn_req.endpoint_name {
        (name.clone(), "mobile".to_string())
    } else {
        ("Android Quick Share".to_string(), "mobile".to_string())
    };
    let sender_peer = PeerSummary {
        alias: peer_alias,
        device_type: peer_dev_type,
        fingerprint: format!(
            "quickshare-{}",
            conn_req.endpoint_id.unwrap_or_else(|| "android".to_string())
        ),
        port: 0,
        ip: Some(peer_ip.to_string()),
        protocol_version: "qs1".to_string(),
    };

    // Bước 2: Bắt tay UKEY2.
    let client_init_raw = read_length_prefixed(stream).await?;
    let (hs, server_init_raw) = Ukey2ServerHandshake::process_client_init(&client_init_raw)?;
    write_length_prefixed(stream, &server_init_raw).await?;

    let client_finish_raw = read_length_prefixed(stream).await?;
    let mut d2d = hs.process_client_finished(&client_finish_raw)?;

    // Bước 3: Đọc ConnectionResponse của sender (unencrypted hoặc encrypted) và gửi lại accept.
    let sender_conn_resp = read_length_prefixed(stream).await?;
    if OfflineFrame::decode(sender_conn_resp.as_slice())
        .ok()
        .and_then(|f| f.v1)
        .and_then(|v| v.r#type)
        != Some(offline_frame_type::CONNECTION_RESPONSE)
    {
        return Err("Expected CONNECTION_RESPONSE".to_string());
    }

    let my_conn_resp = OfflineFrame {
        version: Some(1),
        v1: Some(OfflineV1Frame {
            r#type: Some(offline_frame_type::CONNECTION_RESPONSE),
            connection_request: None,
            connection_response: Some(OfflineConnectionResponseFrame {
                status: Some(0),
                handshake_data: None,
                response: Some(1), // ACCEPT
            }),
            payload_transfer: None,
            keep_alive: None,
            disconnection: None,
        }),
    }
    .encode_to_vec();
    write_length_prefixed(stream, &my_conn_resp).await?;

    // Bước 4 & 5: Giải mã các OfflineFrame tiếp theo tới khi nhận `IntroductionFrame`.
    let sid = Uuid::new_v4().to_string();
    let mut intro_items: Vec<ItemSummary> = Vec::new();
    let mut payload_meta: HashMap<i64, ItemSummary> = HashMap::new();
    let mut text_payload_ids: HashMap<i64, bool> = HashMap::new();
    let mut open_files: HashMap<i64, (PathBuf, BufWriter<File>, u64)> = HashMap::new();
    let mut received_texts: Vec<String> = Vec::new();
    let mut saved_temp_items: Vec<SavedTempItem> = Vec::new();
    let mut byte_buffers: HashMap<i64, Vec<u8>> = HashMap::new();
    let mut completed_bytes: u64 = 0;
    let mut completed_files: usize = 0;
    let mut total_bytes: u64 = 0;
    let mut temp_dir: Option<PathBuf> = None;
    let mut started_at: Option<Instant> = None;
    let mut last_emit = Instant::now() - Duration::from_secs(1);

    loop {
        let encrypted = match read_length_prefixed(stream).await {
            Ok(b) => b,
            Err(_) => break,
        };
        let plain = d2d.decrypt_frame(&encrypted)?;
        let off = OfflineFrame::decode(plain.as_slice())
            .map_err(|e| format!("Decode encrypted OfflineFrame failed: {e}"))?;
        let Some(v1) = off.v1 else { continue };
        match v1.r#type.unwrap_or(0) {
            offline_frame_type::KEEP_ALIVE => {
                let ack = OfflineFrame {
                    version: Some(1),
                    v1: Some(OfflineV1Frame {
                        r#type: Some(offline_frame_type::KEEP_ALIVE),
                        connection_request: None,
                        connection_response: None,
                        payload_transfer: None,
                        keep_alive: Some(KeepAliveFrame { ack: Some(true) }),
                        disconnection: None,
                    }),
                }
                .encode_to_vec();
                let enc = d2d.encrypt_frame(&ack)?;
                write_length_prefixed(stream, &enc).await?;
            }
            offline_frame_type::DISCONNECTION => {
                break;
            }
            offline_frame_type::PAYLOAD_TRANSFER => {
                let Some(pt) = v1.payload_transfer else { continue };
                let Some(hdr) = pt.payload_header else { continue };
                let pid = hdr.id.unwrap_or(0);
                let ptype = hdr.r#type.unwrap_or(1);
                let Some(chunk) = pt.payload_chunk else { continue };
                let body = chunk.body.unwrap_or_default();
                let is_last = (chunk.flags.unwrap_or(0) & 1) != 0 || body.is_empty();

                if ptype == 1 && !payload_meta.contains_key(&pid) && !text_payload_ids.contains_key(&pid) {
                    // BYTES payload mang sharing::nearby::Frame (PairedKeyEncryption / Introduction / ...).
                    let entry = byte_buffers.entry(pid).or_default();
                    entry.extend_from_slice(&body);
                    if !is_last {
                        continue;
                    }
                    let full_bytes = byte_buffers.remove(&pid).unwrap_or_default();
                    let Ok(sframe) = SharingFrame::decode(full_bytes.as_slice()) else {
                        continue;
                    };
                    let Some(sv1) = sframe.v1 else { continue };
                    match sv1.r#type.unwrap_or(0) {
                        sharing_frame_type::PAIRED_KEY_ENCRYPTION => {
                            // Trả lời không ghép tài khoản Google (UNABLE) để chuyển sang bước Introduction + PIN.
                            let resp = SharingFrame {
                                version: Some(1),
                                v1: Some(SharingV1Frame {
                                    r#type: Some(sharing_frame_type::PAIRED_KEY_RESULT),
                                    introduction: None,
                                    connection_response: None,
                                    paired_key_encryption: None,
                                    paired_key_result: Some(PairedKeyResultFrame { status: Some(2) }),
                                }),
                            };
                            send_encrypted_bytes_payload(stream, &mut d2d, &resp.encode_to_vec())
                                .await?;
                        }
                        sharing_frame_type::INTRODUCTION => {
                            let Some(intro) = sv1.introduction else { continue };
                            intro_items.clear();
                            payload_meta.clear();
                            text_payload_ids.clear();
                            total_bytes = 0;

                            for f in intro.file_metadata {
                                let name = sanitize_file_name(
                                    f.name.as_deref().unwrap_or("quickshare_file"),
                                );
                                let fpid = f.payload_id.unwrap_or(0);
                                let fsize = f.size.unwrap_or(0).max(0) as u64;
                                let summary = ItemSummary {
                                    id: fpid.to_string(),
                                    file_name: name.clone(),
                                    relative_path: name,
                                    size: fsize,
                                    mime_type: f
                                        .mime_type
                                        .unwrap_or_else(|| "application/octet-stream".to_string()),
                                    is_text: false,
                                    preview: None,
                                };
                                total_bytes = total_bytes.saturating_add(fsize);
                                payload_meta.insert(fpid, summary.clone());
                                intro_items.push(summary);
                            }

                            for t in intro.text_metadata {
                                let tpid = t.payload_id.unwrap_or(0);
                                let tsize = t.size.unwrap_or(0).max(0) as u64;
                                let is_url = t.r#type == Some(2);
                                let summary = ItemSummary {
                                    id: tpid.to_string(),
                                    file_name: if is_url { "link.txt" } else { "text.txt" }
                                        .to_string(),
                                    relative_path: if is_url { "link.txt" } else { "text.txt" }
                                        .to_string(),
                                    size: tsize,
                                    mime_type: if is_url {
                                        "text/uri-list"
                                    } else {
                                        "text/plain"
                                    }
                                    .to_string(),
                                    is_text: true,
                                    preview: t.text_title,
                                };
                                total_bytes = total_bytes.saturating_add(tsize);
                                text_payload_ids.insert(tpid, true);
                                payload_meta.insert(tpid, summary.clone());
                                intro_items.push(summary);
                            }

                            let (auto_accept, root_dir) = {
                                let g = cfg.read().await;
                                (g.auto_accept, g.temp_root.clone())
                            };
                            let accepted = if auto_accept {
                                true
                            } else {
                                let req_id = Uuid::new_v4().to_string();
                                let rx = register_pending_approval(req_id.clone());
                                push_event(CoreEvent::IncomingRequest {
                                    request_id: req_id.clone(),
                                    source: "quickshare".to_string(),
                                    pin_code: Some(d2d.pin_code.clone()),
                                    sender: sender_peer.clone(),
                                    items: intro_items.clone(),
                                    total_bytes,
                                });
                                let ans = matches!(
                                    tokio::time::timeout(Duration::from_secs(60), rx).await,
                                    Ok(Ok(true))
                                );
                                remove_pending_approval(&req_id);
                                if !ans {
                                    push_event(CoreEvent::RequestDismissed { request_id: req_id });
                                }
                                ans
                            };

                            let resp_frame = SharingFrame {
                                version: Some(1),
                                v1: Some(SharingV1Frame {
                                    r#type: Some(sharing_frame_type::RESPONSE),
                                    introduction: None,
                                    connection_response: Some(SharingConnectionResponseFrame {
                                        status: Some(if accepted { 1 } else { 2 }),
                                    }),
                                    paired_key_encryption: None,
                                    paired_key_result: None,
                                }),
                            };
                            send_encrypted_bytes_payload(
                                stream,
                                &mut d2d,
                                &resp_frame.encode_to_vec(),
                            )
                            .await?;

                            if !accepted {
                                return Ok(());
                            }
                            if !payload_meta.is_empty() {
                                let dir = PathBuf::from(root_dir).join(&sid);
                                let _ = fs::create_dir_all(&dir).await;
                                temp_dir = Some(dir);
                            }
                            started_at = Some(Instant::now());
                            push_event(CoreEvent::TransferProgress {
                                session_id: sid.clone(),
                                direction: "receive".to_string(),
                                source: "quickshare".to_string(),
                                peer: sender_peer.clone(),
                                status: "transferring".to_string(),
                                items: intro_items.clone(),
                                current_file_name: intro_items
                                    .first()
                                    .map(|i| i.file_name.clone()),
                                completed_files: 0,
                                total_files: intro_items.len(),
                                transferred_bytes: 0,
                                total_bytes,
                                bytes_per_second: 0.0,
                                received_texts: Vec::new(),
                                saved_temp_items: Vec::new(),
                                error_message: None,
                            });
                        }
                        _ => {}
                    }
                } else if let Some(item_meta) = payload_meta.get(&pid).cloned() {
                    // Dữ liệu FILE hoặc TEXT đang đến cho payload_id đã khai báo trong IntroductionFrame.
                    if text_payload_ids.contains_key(&pid) {
                        let buf = byte_buffers.entry(pid).or_default();
                        buf.extend_from_slice(&body);
                        if is_last {
                            let full = byte_buffers.remove(&pid).unwrap_or_default();
                            let len = full.len() as u64;
                            let txt = String::from_utf8_lossy(&full).to_string();
                            received_texts.push(txt.clone());
                            saved_temp_items.push(SavedTempItem {
                                id: item_meta.id.clone(),
                                file_name: item_meta.file_name.clone(),
                                relative_path: item_meta.relative_path.clone(),
                                mime_type: item_meta.mime_type.clone(),
                                size: len,
                                temp_path: None,
                                text_content: Some(txt),
                            });
                            completed_bytes = completed_bytes.saturating_add(len);
                            completed_files += 1;
                        }
                    } else {
                        if !open_files.contains_key(&pid) {
                            let dir = temp_dir.clone().unwrap_or_else(std::env::temp_dir);
                            let ppath = dir.join(format!("{pid}.part"));
                            let f = File::create(&ppath)
                                .await
                                .map_err(|e| format!("Create Quick Share temp file failed: {e}"))?;
                            open_files.insert(
                                pid,
                                (ppath, BufWriter::with_capacity(1024 * 1024, f), 0),
                            );
                        }
                        if let Some((path, writer, acc)) = open_files.get_mut(&pid) {
                            if !body.is_empty() {
                                writer
                                    .write_all(&body)
                                    .await
                                    .map_err(|e| format!("Write Quick Share chunk failed: {e}"))?;
                                *acc = acc.saturating_add(body.len() as u64);
                            }
                            if is_last {
                                writer
                                    .flush()
                                    .await
                                    .map_err(|e| format!("Flush failed: {e}"))?;
                                let done_size = *acc;
                                let done_path = path.to_string_lossy().to_string();
                                open_files.remove(&pid);
                                completed_bytes = completed_bytes.saturating_add(done_size);
                                completed_files += 1;
                                saved_temp_items.push(SavedTempItem {
                                    id: item_meta.id.clone(),
                                    file_name: item_meta.file_name.clone(),
                                    relative_path: item_meta.relative_path.clone(),
                                    mime_type: item_meta.mime_type.clone(),
                                    size: done_size,
                                    temp_path: Some(done_path),
                                    text_content: None,
                                });
                            }
                        }
                    }

                    let in_flight: u64 = open_files.values().map(|(_, _, sz)| *sz).sum();
                    let cur_total = completed_bytes.saturating_add(in_flight);
                    let elapsed = started_at
                        .map(|s| s.elapsed().as_secs_f64())
                        .unwrap_or(0.1);
                    let speed = if elapsed > 0.05 {
                        (cur_total as f64) / elapsed
                    } else {
                        0.0
                    };

                    if completed_files >= intro_items.len() && !intro_items.is_empty() {
                        push_event(CoreEvent::TransferProgress {
                            session_id: sid.clone(),
                            direction: "receive".to_string(),
                            source: "quickshare".to_string(),
                            peer: sender_peer.clone(),
                            status: "completed".to_string(),
                            items: intro_items.clone(),
                            current_file_name: Some(item_meta.file_name.clone()),
                            completed_files,
                            total_files: intro_items.len(),
                            transferred_bytes: total_bytes.max(cur_total),
                            total_bytes: total_bytes.max(cur_total),
                            bytes_per_second: speed,
                            received_texts: received_texts.clone(),
                            saved_temp_items: saved_temp_items.clone(),
                            error_message: None,
                        });
                        break;
                    } else if last_emit.elapsed() >= Duration::from_millis(120) {
                        last_emit = Instant::now();
                        push_event(CoreEvent::TransferProgress {
                            session_id: sid.clone(),
                            direction: "receive".to_string(),
                            source: "quickshare".to_string(),
                            peer: sender_peer.clone(),
                            status: "transferring".to_string(),
                            items: intro_items.clone(),
                            current_file_name: Some(item_meta.file_name.clone()),
                            completed_files,
                            total_files: intro_items.len(),
                            transferred_bytes: cur_total,
                            total_bytes: total_bytes.max(cur_total),
                            bytes_per_second: speed,
                            received_texts: Vec::new(),
                            saved_temp_items: Vec::new(),
                            error_message: None,
                        });
                    }
                }
            }
            _ => {}
        }
    }

    Ok(())
}

async fn send_encrypted_bytes_payload<W: AsyncWrite + Unpin>(
    stream: &mut W,
    d2d: &mut ukey2::D2DSession,
    payload: &[u8],
) -> Result<(), String> {
    let pid = (rand::rngs::OsRng.next_u64() & 0x7FFF_FFFF_FFFF_FFFF) as i64;
    let data_frame = OfflineFrame {
        version: Some(1),
        v1: Some(OfflineV1Frame {
            r#type: Some(offline_frame_type::PAYLOAD_TRANSFER),
            connection_request: None,
            connection_response: None,
            payload_transfer: Some(proto::PayloadTransferFrame {
                packet_type: Some(1),
                payload_header: Some(proto::PayloadHeader {
                    id: Some(pid),
                    r#type: Some(1),
                    total_size: Some(payload.len() as i64),
                    is_sensitive: Some(false),
                    file_name: None,
                    parent_folder: None,
                }),
                payload_chunk: Some(proto::PayloadChunk {
                    offset: Some(0),
                    flags: Some(0),
                    body: Some(payload.to_vec()),
                }),
            }),
            keep_alive: None,
            disconnection: None,
        }),
    };
    let enc1 = d2d.encrypt_frame(&data_frame.encode_to_vec())?;
    write_length_prefixed(stream, &enc1).await?;

    let end_frame = OfflineFrame {
        version: Some(1),
        v1: Some(OfflineV1Frame {
            r#type: Some(offline_frame_type::PAYLOAD_TRANSFER),
            connection_request: None,
            connection_response: None,
            payload_transfer: Some(proto::PayloadTransferFrame {
                packet_type: Some(1),
                payload_header: Some(proto::PayloadHeader {
                    id: Some(pid),
                    r#type: Some(1),
                    total_size: Some(payload.len() as i64),
                    is_sensitive: Some(false),
                    file_name: None,
                    parent_folder: None,
                }),
                payload_chunk: Some(proto::PayloadChunk {
                    offset: Some(payload.len() as i64),
                    flags: Some(1), // LAST_CHUNK
                    body: Some(Vec::new()),
                }),
            }),
            keep_alive: None,
            disconnection: None,
        }),
    };
    let enc2 = d2d.encrypt_frame(&end_frame.encode_to_vec())?;
    write_length_prefixed(stream, &enc2).await
}

pub async fn read_length_prefixed<R: AsyncRead + Unpin>(stream: &mut R) -> Result<Vec<u8>, String> {
    let mut len_buf = [0u8; 4];
    stream
        .read_exact(&mut len_buf)
        .await
        .map_err(|e| format!("Read frame len error: {e}"))?;
    let len = u32::from_be_bytes(len_buf) as usize;
    if len == 0 || len > 16 * 1024 * 1024 {
        return Err(format!("Invalid frame length: {len}"));
    }
    let mut body = vec![0u8; len];
    stream
        .read_exact(&mut body)
        .await
        .map_err(|e| format!("Read frame body error: {e}"))?;
    Ok(body)
}

pub async fn write_length_prefixed<W: AsyncWrite + Unpin>(
    stream: &mut W,
    data: &[u8],
) -> Result<(), String> {
    let len = (data.len() as u32).to_be_bytes();
    stream
        .write_all(&len)
        .await
        .map_err(|e| format!("Write frame len error: {e}"))?;
    stream
        .write_all(data)
        .await
        .map_err(|e| format!("Write frame body error: {e}"))?;
    stream.flush().await.map_err(|e| e.to_string())
}
