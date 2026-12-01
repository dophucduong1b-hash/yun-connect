use crate::events::{
    push_event, register_pending_approval, remove_pending_approval, CoreEvent, ItemSummary,
    PeerSummary, SavedTempItem,
};
use crate::http_utils::{read_body_bounded, read_http_head, sanitize_file_name, ParsedHttpHead};
use crate::tls::tune_tcp_stream;
use once_cell::sync::Lazy;
use std::path::PathBuf;
use std::sync::{Arc, Mutex as StdMutex};
use std::time::Duration;
use tokio::fs::{self, File};
use tokio::io::{AsyncReadExt, AsyncWrite, AsyncWriteExt, BufWriter};
use tokio::net::TcpListener;
use tokio::sync::{oneshot, RwLock};
use uuid::Uuid;

struct WebDropConfig {
    alias: String,
    temp_root: String,
    auto_accept: bool,
}

struct WebDropHandle {
    port: u16,
    config: Arc<RwLock<WebDropConfig>>,
    shutdown_tx: Option<oneshot::Sender<()>>,
    task: tokio::task::JoinHandle<()>,
}

static WEB_DROP_HANDLE: Lazy<StdMutex<Option<WebDropHandle>>> =
    Lazy::new(|| StdMutex::new(None));

pub async fn start_web_drop(
    rt: &tokio::runtime::Handle,
    port: u16,
    alias: String,
    temp_root: String,
    auto_accept: bool,
) -> Result<u16, String> {
    stop_web_drop().await;

    let std_listener = std::net::TcpListener::bind(("0.0.0.0", port))
        .or_else(|_| std::net::TcpListener::bind(("0.0.0.0", 0)))
        .map_err(|e| format!("Web Drop bind failed: {e}"))?;
    std_listener
        .set_nonblocking(true)
        .map_err(|e| format!("Web Drop set_nonblocking failed: {e}"))?;
    let listener = TcpListener::from_std(std_listener)
        .map_err(|e| format!("Web Drop listener failed: {e}"))?;
    let bound_port = listener.local_addr().map_err(|e| e.to_string())?.port();

    let shared_cfg = Arc::new(RwLock::new(WebDropConfig {
        alias,
        temp_root,
        auto_accept,
    }));
    let cfg_clone = Arc::clone(&shared_cfg);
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
                        if let Ok(mut stream) = tokio::net::TcpStream::from_std(std_ref) {
                            let cfg_c = Arc::clone(&cfg_clone);
                            let peer_ip = peer_addr.ip().to_string();
                            tokio::spawn(async move {
                                handle_web_conn(&mut stream, &peer_ip, &cfg_c).await;
                            });
                        }
                    }
                }
            }
        }
    });

    if let Ok(mut guard) = WEB_DROP_HANDLE.lock() {
        *guard = Some(WebDropHandle {
            port: bound_port,
            config: shared_cfg,
            shutdown_tx: Some(shutdown_tx),
            task,
        });
    }
    Ok(bound_port)
}

pub fn update_web_drop_info(alias: String, auto_accept: bool) {
    let cfg = WEB_DROP_HANDLE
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

pub async fn stop_web_drop() {
    let prev = WEB_DROP_HANDLE.lock().ok().and_then(|mut g| g.take());
    if let Some(mut handle) = prev {
        if let Some(tx) = handle.shutdown_tx.take() {
            let _ = tx.send(());
        }
        let _ = tokio::time::timeout(Duration::from_millis(300), &mut handle.task).await;
        handle.task.abort();
    }
}

pub fn current_web_drop_port() -> Option<u16> {
    WEB_DROP_HANDLE
        .lock()
        .ok()
        .and_then(|g| g.as_ref().map(|h| h.port))
}

async fn handle_web_conn(
    stream: &mut tokio::net::TcpStream,
    peer_ip: &str,
    cfg: &Arc<RwLock<WebDropConfig>>,
) {
    let head = match read_http_head(stream).await {
        Ok(Some(h)) => h,
        _ => return,
    };

    if head.method == "GET" && head.path == "/" {
        let alias = cfg.read().await.alias.clone();
        let html = render_web_drop_html(&alias);
        let _ = write_http_response(
            stream,
            200,
            "OK",
            "text/html; charset=utf-8",
            html.as_bytes(),
        )
        .await;
        return;
    }

    if head.method == "POST" && head.path == "/api/web-text" {
        let Ok((body, _)) = read_body_bounded(stream, &head, 1024 * 1024).await else {
            let _ = write_http_response(
                stream,
                400,
                "Bad Request",
                "application/json",
                br#"{"error":"invalid_body"}"#,
            )
            .await;
            return;
        };
        #[derive(serde::Deserialize)]
        struct TextBody {
            text: String,
        }
        let parsed = match serde_json::from_slice::<TextBody>(&body) {
            Ok(v) if !v.text.trim().is_empty() => v,
            _ => {
                let _ = write_http_response(
                    stream,
                    400,
                    "Bad Request",
                    "application/json",
                    br#"{"error":"empty_text"}"#,
                )
                .await;
                return;
            }
        };
        let clean = parsed.text.trim().to_string();
        let item_id = Uuid::new_v4().to_string();
        let is_link = clean.starts_with("http://") || clean.starts_with("https://");
        let summary = ItemSummary {
            id: item_id.clone(),
            file_name: if is_link { "link.txt" } else { "text.txt" }.to_string(),
            relative_path: if is_link { "link.txt" } else { "text.txt" }.to_string(),
            size: clean.len() as u64,
            mime_type: if is_link { "text/uri-list" } else { "text/plain" }.to_string(),
            is_text: true,
            preview: Some(clean.chars().take(200).collect()),
        };
        let peer = PeerSummary {
            alias: format!("Browser ({peer_ip})"),
            device_type: "unknown".to_string(),
            fingerprint: "web-drop".to_string(),
            port: 0,
            ip: Some(peer_ip.to_string()),
            protocol_version: "1".to_string(),
        };

        let auto_accept = cfg.read().await.auto_accept;
        if !auto_accept {
            let req_id = Uuid::new_v4().to_string();
            let rx = register_pending_approval(req_id.clone());
            push_event(CoreEvent::IncomingRequest {
                request_id: req_id.clone(),
                source: "webdrop".to_string(),
                pin_code: None,
                sender: peer.clone(),
                items: vec![summary.clone()],
                total_bytes: clean.len() as u64,
            });
            let accepted = matches!(
                tokio::time::timeout(Duration::from_secs(60), rx).await,
                Ok(Ok(true))
            );
            remove_pending_approval(&req_id);
            if !accepted {
                push_event(CoreEvent::RequestDismissed { request_id: req_id });
                let _ = write_http_response(
                    stream,
                    403,
                    "Forbidden",
                    "application/json",
                    br#"{"error":"declined"}"#,
                )
                .await;
                return;
            }
        }

        let sid = Uuid::new_v4().to_string();
        push_event(CoreEvent::TransferProgress {
            session_id: sid,
            direction: "receive".to_string(),
            source: "webdrop".to_string(),
            peer,
            status: "completed".to_string(),
            items: vec![summary],
            current_file_name: None,
            completed_files: 1,
            total_files: 1,
            transferred_bytes: clean.len() as u64,
            total_bytes: clean.len() as u64,
            bytes_per_second: clean.len() as f64,
            received_texts: vec![clean.clone()],
            saved_temp_items: vec![SavedTempItem {
                id: item_id,
                file_name: if is_link { "link.txt" } else { "text.txt" }.to_string(),
                relative_path: if is_link { "link.txt" } else { "text.txt" }.to_string(),
                mime_type: if is_link { "text/uri-list" } else { "text/plain" }.to_string(),
                size: clean.len() as u64,
                temp_path: None,
                text_content: Some(clean),
            }],
            error_message: None,
        });

        let _ = write_http_response(
            stream,
            200,
            "OK",
            "application/json",
            br#"{"status":"ok"}"#,
        )
        .await;
        return;
    }

    if head.method == "POST" && head.path == "/api/web-upload" {
        handle_stream_file_upload(stream, head, peer_ip, cfg).await;
        return;
    }

    let _ = write_http_response(stream, 404, "Not Found", "text/plain", b"Not Found").await;
}

async fn handle_stream_file_upload(
    stream: &mut tokio::net::TcpStream,
    head: ParsedHttpHead,
    peer_ip: &str,
    cfg: &Arc<RwLock<WebDropConfig>>,
) {
    let raw_name = head
        .query
        .get("name")
        .map(String::as_str)
        .unwrap_or("webdrop_file.bin");
    let safe_name = sanitize_file_name(raw_name);
    let content_len = match head.content_length {
        Some(len) if len > 0 => len,
        _ => {
            let _ = write_http_response(
                stream,
                400,
                "Bad Request",
                "application/json",
                br#"{"error":"content_length_required"}"#,
            )
            .await;
            return;
        }
    };
    let mime = head
        .query
        .get("mime")
        .cloned()
        .filter(|s| !s.trim().is_empty())
        .unwrap_or_else(|| "application/octet-stream".to_string());

    let item_id = Uuid::new_v4().to_string();
    let summary = ItemSummary {
        id: item_id.clone(),
        file_name: safe_name.clone(),
        relative_path: safe_name.clone(),
        size: content_len,
        mime_type: mime.clone(),
        is_text: false,
        preview: None,
    };
    let peer = PeerSummary {
        alias: format!("Browser ({peer_ip})"),
        device_type: "unknown".to_string(),
        fingerprint: "web-drop".to_string(),
        port: 0,
        ip: Some(peer_ip.to_string()),
        protocol_version: "1".to_string(),
    };

    let (auto_accept, temp_root) = {
        let g = cfg.read().await;
        (g.auto_accept, g.temp_root.clone())
    };
    if !auto_accept {
        let req_id = Uuid::new_v4().to_string();
        let rx = register_pending_approval(req_id.clone());
        push_event(CoreEvent::IncomingRequest {
            request_id: req_id.clone(),
            source: "webdrop".to_string(),
            pin_code: None,
            sender: peer.clone(),
            items: vec![summary.clone()],
            total_bytes: content_len,
        });
        let accepted = matches!(
            tokio::time::timeout(Duration::from_secs(60), rx).await,
            Ok(Ok(true))
        );
        remove_pending_approval(&req_id);
        if !accepted {
            push_event(CoreEvent::RequestDismissed { request_id: req_id });
            let _ = write_http_response(
                stream,
                403,
                "Forbidden",
                "application/json",
                br#"{"error":"declined"}"#,
            )
            .await;
            return;
        }
    }

    let sid = Uuid::new_v4().to_string();
    let dir = PathBuf::from(temp_root).join(&sid);
    if fs::create_dir_all(&dir).await.is_err() {
        let _ = write_http_response(
            stream,
            500,
            "Internal Server Error",
            "application/json",
            br#"{"error":"io"}"#,
        )
        .await;
        return;
    }
    let part_path = dir.join(format!("{item_id}.part"));
    let Ok(file) = File::create(&part_path).await else {
        let _ = write_http_response(
            stream,
            500,
            "Internal Server Error",
            "application/json",
            br#"{"error":"io"}"#,
        )
        .await;
        return;
    };
    let mut writer = BufWriter::with_capacity(2 * 1024 * 1024, file);

    let started = std::time::Instant::now();
    let mut received: u64 = 0;
    let init_take = head.leftover.len().min(content_len as usize);
    if init_take > 0 {
        if writer.write_all(&head.leftover[..init_take]).await.is_err() {
            let _ = fs::remove_dir_all(&dir).await;
            return;
        }
        received += init_take as u64;
    }

    let mut buf = vec![0u8; 256 * 1024];
    while received < content_len {
        let rem = (content_len - received) as usize;
        let max_read = rem.min(buf.len());
        match stream.read(&mut buf[..max_read]).await {
            Ok(0) | Err(_) => {
                let _ = fs::remove_dir_all(&dir).await;
                push_event(CoreEvent::TransferProgress {
                    session_id: sid,
                    direction: "receive".to_string(),
                    source: "webdrop".to_string(),
                    peer,
                    status: "failed".to_string(),
                    items: vec![summary],
                    current_file_name: Some(safe_name),
                    completed_files: 0,
                    total_files: 1,
                    transferred_bytes: received,
                    total_bytes: content_len,
                    bytes_per_second: 0.0,
                    received_texts: Vec::new(),
                    saved_temp_items: Vec::new(),
                    error_message: Some("Web upload interrupted".to_string()),
                });
                return;
            }
            Ok(n) => {
                if writer.write_all(&buf[..n]).await.is_err() {
                    let _ = fs::remove_dir_all(&dir).await;
                    return;
                }
                received += n as u64;
            }
        }
    }
    let _ = writer.flush().await;

    let elapsed = started.elapsed().as_secs_f64();
    let speed = if elapsed > 0.05 {
        (received as f64) / elapsed
    } else {
        received as f64
    };

    push_event(CoreEvent::TransferProgress {
        session_id: sid,
        direction: "receive".to_string(),
        source: "webdrop".to_string(),
        peer,
        status: "completed".to_string(),
        items: vec![summary],
        current_file_name: Some(safe_name.clone()),
        completed_files: 1,
        total_files: 1,
        transferred_bytes: received,
        total_bytes: content_len,
        bytes_per_second: speed,
        received_texts: Vec::new(),
        saved_temp_items: vec![SavedTempItem {
            id: item_id,
            file_name: safe_name,
            relative_path: raw_name.to_string(),
            mime_type: mime,
            size: received,
            temp_path: Some(part_path.to_string_lossy().to_string()),
            text_content: None,
        }],
        error_message: None,
    });

    let _ = write_http_response(
        stream,
        200,
        "OK",
        "application/json",
        br#"{"status":"ok"}"#,
    )
    .await;
}

async fn write_http_response<W: AsyncWrite + Unpin>(
    stream: &mut W,
    status: u16,
    reason: &str,
    content_type: &str,
    body: &[u8],
) -> Result<(), ()> {
    let head = format!(
        "HTTP/1.1 {status} {reason}\r\nContent-Type: {content_type}\r\nContent-Length: {}\r\nConnection: close\r\nAccess-Control-Allow-Origin: *\r\n\r\n",
        body.len()
    );
    stream.write_all(head.as_bytes()).await.map_err(|_| ())?;
    stream.write_all(body).await.map_err(|_| ())?;
    stream.flush().await.map_err(|_| ())?;
    Ok(())
}

fn render_web_drop_html(alias: &str) -> String {
    let escaped_alias = alias
        .replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;");
    format!(
        r#"<!doctype html>
<html lang="vi">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>YunConnect Web Drop</title>
<style>
  :root {{ --bg:#ffffff; --card:#f8faff; --text:#0b1b33; --muted:#55627a; --primary:#1f6feb; --border:rgba(40,70,130,.15); }}
  @media (prefers-color-scheme: dark) {{
    :root {{ --bg:#0e1525; --card:#172236; --text:#f1f5fb; --muted:#94a3b8; --primary:#4d94ff; --border:rgba(144,180,232,.22); }}
  }}
  * {{ box-sizing:border-box; font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif; }}
  body {{ margin:0; min-height:100vh; background:var(--bg); color:var(--text); display:flex; align-items:center; justify-content:center; padding:20px; }}
  .box {{ width:100%; max-width:480px; background:var(--card); border:1px solid var(--border); border-radius:28px; padding:24px; }}
  h1 {{ margin:0 0 6px; font-size:24px; }}
  p {{ margin:0 0 18px; color:var(--muted); font-size:14px; }}
  .drop {{ border:2px dashed var(--primary); border-radius:20px; padding:28px 16px; text-align:center; cursor:pointer; margin-bottom:14px; }}
  textarea {{ width:100%; min-height:84px; padding:12px; border-radius:14px; border:1px solid var(--border); background:var(--bg); color:var(--text); font-size:14px; resize:vertical; }}
  .row {{ display:flex; gap:10px; margin-top:10px; }}
  button {{ flex:1; border:0; border-radius:14px; padding:12px 16px; font-size:14px; font-weight:600; cursor:pointer; background:var(--primary); color:#fff; }}
  #st {{ margin-top:14px; font-size:13px; color:var(--muted); word-break:break-word; }}
  progress {{ width:100%; height:8px; margin-top:8px; display:none; }}
</style>
</head>
<body>
<div class="box">
  <h1>YunConnect Web Drop</h1>
  <p>Gửi nhanh tới <strong>{escaped_alias}</strong> (Safari iPhone, Mac, Windows đều dùng được)</p>
  <label class="drop" id="dz">
    <div>Chọn hoặc kéo thả nhiều tệp vào đây</div>
    <input id="fi" type="file" multiple hidden>
  </label>
  <textarea id="tx" placeholder="Hoặc dán văn bản / liên kết..."></textarea>
  <div class="row">
    <button onclick="sendText()">Gửi văn bản</button>
  </div>
  <progress id="pg" max="100" value="0"></progress>
  <div id="st">Sẵn sàng.</div>
</div>
<script>
const fi=document.getElementById('fi'),dz=document.getElementById('dz'),st=document.getElementById('st'),pg=document.getElementById('pg');
dz.addEventListener('dragover',e=>{{e.preventDefault();dz.style.opacity='.7'}});
dz.addEventListener('dragleave',()=>{{dz.style.opacity='1'}});
dz.addEventListener('drop',e=>{{e.preventDefault();dz.style.opacity='1';uploadFiles(e.dataTransfer.files)}});
fi.addEventListener('change',()=>uploadFiles(fi.files));
async function uploadFiles(files){{
  if(!files||!files.length)return;
  pg.style.display='block';
  for(let i=0;i<files.length;i++){{
    const f=files[i];
    st.textContent='Đang gửi '+(i+1)+'/'+files.length+': '+f.name;
    await new Promise((res,rej)=>{{
      const x=new XMLHttpRequest();
      x.open('POST','/api/web-upload?name='+encodeURIComponent(f.name)+'&mime='+encodeURIComponent(f.type||'application/octet-stream'));
      x.upload.onprogress=e=>{{if(e.lengthComputable)pg.value=(e.loaded/e.total)*100;}};
      x.onload=()=>x.status===200?res():rej(x.responseText||x.status);
      x.onerror=()=>rej('Lỗi mạng');
      x.send(f);
    }}).catch(err=>{{st.textContent='Lỗi: '+err;throw err;}});
  }}
  pg.value=100;
  st.textContent='Đã gửi xong '+files.length+' tệp!';
}}
async function sendText(){{
  const v=document.getElementById('tx').value.trim();
  if(!v)return;
  st.textContent='Đang gửi văn bản...';
  const r=await fetch('/api/web-text',{{method:'POST',headers:{{'Content-Type':'application/json'}},body:JSON.stringify({{text:v}})}});
  st.textContent=r.ok?'Đã gửi văn bản!':'Bị từ chối ('+r.status+')';
  if(r.ok)document.getElementById('tx').value='';
}}
</script>
</body>
</html>"#
    )
}
