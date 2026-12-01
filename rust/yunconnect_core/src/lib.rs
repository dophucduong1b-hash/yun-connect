pub mod events;
pub mod http_client;
pub mod http_server;
pub mod http_utils;
pub mod quickshare;
pub mod tls;
pub mod web_drop;

use events::{drain_events_json, resolve_pending_approval};
use http_client::{cancel_active_send, spawn_send_job, SendJobInput};
use http_server::{
    cancel_active_receive, start_https_server, stop_https_server, update_server_info,
    SelfDeviceConfig,
};
use once_cell::sync::Lazy;
use quickshare::{
    start_quickshare, stop_quickshare, update_quickshare_info, QuickShareConfig,
};
use std::ffi::{CStr, CString};
use std::os::raw::{c_char, c_int};
use tokio::runtime::Runtime;
use web_drop::{start_web_drop, stop_web_drop, update_web_drop_info};

static RUNTIME: Lazy<Runtime> = Lazy::new(|| {
    tokio::runtime::Builder::new_multi_thread()
        .worker_threads(4)
        .enable_all()
        .thread_name("yunconnect-rust")
        .build()
        .expect("Failed to create YunConnect Tokio runtime")
});

unsafe fn read_c_str(ptr: *const c_char) -> String {
    if ptr.is_null() {
        return String::new();
    }
    CStr::from_ptr(ptr).to_string_lossy().into_owned()
}

fn into_c_str(s: String) -> *mut c_char {
    CString::new(s)
        .unwrap_or_else(|_| CString::new("{}").unwrap())
        .into_raw()
}

#[no_mangle]
pub extern "C" fn yunconnect_version() -> *mut c_char {
    into_c_str("2.0.0-rust".to_string())
}

#[no_mangle]
pub extern "C" fn yunconnect_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe {
            let _ = CString::from_raw(ptr);
        }
    }
}

#[no_mangle]
pub extern "C" fn yunconnect_poll_events() -> *mut c_char {
    into_c_str(drain_events_json())
}

#[no_mangle]
pub extern "C" fn yunconnect_respond_incoming(request_id: *const c_char, accepted: c_int) -> c_int {
    let rid = unsafe { read_c_str(request_id) };
    if resolve_pending_approval(&rid, accepted != 0) {
        1
    } else {
        0
    }
}

#[no_mangle]
pub extern "C" fn yunconnect_server_start(
    cert_pem: *const c_char,
    key_pem: *const c_char,
    config_json: *const c_char,
) -> c_int {
    let cert = unsafe { read_c_str(cert_pem) };
    let key = unsafe { read_c_str(key_pem) };
    let cfg_str = unsafe { read_c_str(config_json) };
    let cfg: SelfDeviceConfig = match serde_json::from_str(&cfg_str) {
        Ok(c) => c,
        Err(_) => return -1,
    };
    let handle = RUNTIME.handle().clone();
    match RUNTIME.block_on(start_https_server(&handle, &cert, &key, cfg)) {
        Ok(port) => port as c_int,
        Err(_) => -2,
    }
}

#[no_mangle]
pub extern "C" fn yunconnect_server_update_info(alias: *const c_char, auto_accept: c_int) {
    let alias_str = unsafe { read_c_str(alias) };
    let accept = auto_accept != 0;
    update_server_info(alias_str.clone(), accept);
    update_quickshare_info(alias_str.clone(), accept);
    update_web_drop_info(alias_str, accept);
}

#[no_mangle]
pub extern "C" fn yunconnect_server_stop() {
    RUNTIME.block_on(stop_https_server());
}

#[no_mangle]
pub extern "C" fn yunconnect_cancel_receive() {
    RUNTIME.block_on(cancel_active_receive());
}

#[no_mangle]
pub extern "C" fn yunconnect_send_start(payload_json: *const c_char) -> *mut c_char {
    let raw = unsafe { read_c_str(payload_json) };
    let input: SendJobInput = match serde_json::from_str(&raw) {
        Ok(v) => v,
        Err(e) => return into_c_str(format!("ERR:{e}")),
    };
    let handle = RUNTIME.handle().clone();
    let job_id = spawn_send_job(&handle, input);
    into_c_str(job_id)
}

#[no_mangle]
pub extern "C" fn yunconnect_send_cancel() {
    cancel_active_send();
}

#[no_mangle]
pub extern "C" fn yunconnect_quickshare_start(
    alias: *const c_char,
    device_type: *const c_char,
    temp_root: *const c_char,
    auto_accept: c_int,
) -> c_int {
    let cfg = QuickShareConfig {
        alias: unsafe { read_c_str(alias) },
        device_type: unsafe { read_c_str(device_type) },
        temp_root: unsafe { read_c_str(temp_root) },
        auto_accept: auto_accept != 0,
    };
    let handle = RUNTIME.handle().clone();
    match RUNTIME.block_on(start_quickshare(&handle, cfg)) {
        Ok(port) => port as c_int,
        Err(_) => -1,
    }
}

#[no_mangle]
pub extern "C" fn yunconnect_quickshare_stop() {
    RUNTIME.block_on(stop_quickshare());
}

#[no_mangle]
pub extern "C" fn yunconnect_webdrop_start(
    port: c_int,
    alias: *const c_char,
    temp_root: *const c_char,
    auto_accept: c_int,
) -> c_int {
    let alias_s = unsafe { read_c_str(alias) };
    let root_s = unsafe { read_c_str(temp_root) };
    let handle = RUNTIME.handle().clone();
    match RUNTIME.block_on(start_web_drop(
        &handle,
        port.clamp(0, 65535) as u16,
        alias_s,
        root_s,
        auto_accept != 0,
    )) {
        Ok(bound) => bound as c_int,
        Err(_) => -1,
    }
}

#[no_mangle]
pub extern "C" fn yunconnect_webdrop_stop() {
    RUNTIME.block_on(stop_web_drop());
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::quickshare::ukey2::Ukey2ServerHandshake;
    use std::sync::Arc;
    use crate::events::{ItemSummary, PeerSummary};
    use crate::http_client::{execute_send_job_for_test, SendJobItem};
    use crate::quickshare::proto::{
        offline_frame_type, sharing_frame_type, ConnectionRequestFrame, IntroductionFrame,
        OfflineConnectionResponseFrame, OfflineFrame, OfflineV1Frame, PairedKeyEncryptionFrame,
        PayloadChunk, PayloadHeader, PayloadTransferFrame, QuickShareFileMetadata,
        QuickShareTextMetadata, SharingFrame, SharingV1Frame,
    };
    use crate::quickshare::ukey2::{
        client_ukey2_complete, client_ukey2_handshake_init, D2DSession,
    };
    use crate::quickshare::{
        encode_endpoint_info, handle_quickshare_connection, parse_endpoint_info, read_length_prefixed,
        write_length_prefixed,
    };
    use crate::tls::fingerprint_from_der;
    use prost::Message;
    use std::io::Write;
    use tokio::io::{AsyncReadExt, AsyncWriteExt};

    #[test]
    fn quickshare_endpoint_info_roundtrip() {
        let raw = encode_endpoint_info("Pixel 9 Pro", "mobile");
        let (name, dtype) = parse_endpoint_info(&raw);
        assert_eq!(name, "Pixel 9 Pro");
        assert_eq!(dtype, "mobile");
    }

    #[test]
    fn quickshare_pin_and_d2d_encryption_work() {
        let (c_secret, m1, m3) = client_ukey2_handshake_init();
        let (hs, m2) = Ukey2ServerHandshake::process_client_init(&m1).unwrap();
        let mut s_d2d = hs.process_client_finished(&m3).unwrap();
        let mut c_d2d = client_ukey2_complete(c_secret, &m1, &m2).unwrap();

        assert_eq!(s_d2d.pin_code, c_d2d.pin_code);
        assert_eq!(s_d2d.pin_code.len(), 4);

        let sealed = c_d2d.encrypt_frame(b"hello-quickshare-pin").unwrap();
        let opened = s_d2d.decrypt_frame(&sealed).unwrap();
        assert_eq!(opened, b"hello-quickshare-pin");

        let back = s_d2d.encrypt_frame(b"server-ack").unwrap();
        assert_eq!(c_d2d.decrypt_frame(&back).unwrap(), b"server-ack");
        let _ = D2DSession::pin_from_auth_string(&s_d2d.auth_string);
    }

    #[test]
    fn quickshare_full_loopback_transfer_file_and_text() {
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let tmp = std::env::temp_dir().join(format!("qs_test_{}", uuid::Uuid::new_v4()));
            tokio::fs::create_dir_all(&tmp).await.unwrap();
            let cfg = Arc::new(tokio::sync::RwLock::new(QuickShareConfig {
                alias: "YunMac".to_string(),
                device_type: "desktop".to_string(),
                temp_root: tmp.to_string_lossy().to_string(),
                auto_accept: true,
            }));

            let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
            let port = listener.local_addr().unwrap().port();

            let cfg_srv = Arc::clone(&cfg);
            let srv_task = tokio::spawn(async move {
                let (mut sock, addr) = listener.accept().await.unwrap();
                handle_quickshare_connection(&mut sock, &addr.ip().to_string(), &cfg_srv)
                    .await
                    .unwrap();
            });

            let mut cli = tokio::net::TcpStream::connect(("127.0.0.1", port))
                .await
                .unwrap();

            // 1. ConnectionRequest
            let cr = OfflineFrame {
                version: Some(1),
                v1: Some(OfflineV1Frame {
                    r#type: Some(offline_frame_type::CONNECTION_REQUEST),
                    connection_request: Some(ConnectionRequestFrame {
                        endpoint_id: Some("ABCD".to_string()),
                        endpoint_name: Some("AndroidPhone".to_string()),
                        handshake_data: None,
                        nonce: Some(1),
                        mediums: vec![2],
                        endpoint_info: Some(encode_endpoint_info("Pixel 8", "mobile")),
                    }),
                    connection_response: None,
                    payload_transfer: None,
                    keep_alive: None,
                    disconnection: None,
                }),
            }
            .encode_to_vec();
            write_length_prefixed(&mut cli, &cr).await.unwrap();

            // 2. UKEY2
            let (c_sec, m1, m3) = client_ukey2_handshake_init();
            write_length_prefixed(&mut cli, &m1).await.unwrap();
            let m2 = read_length_prefixed(&mut cli).await.unwrap();
            write_length_prefixed(&mut cli, &m3).await.unwrap();
            let mut c_d2d = client_ukey2_complete(c_sec, &m1, &m2).unwrap();

            // 3. ConnectionResponse
            let cresp = OfflineFrame {
                version: Some(1),
                v1: Some(OfflineV1Frame {
                    r#type: Some(offline_frame_type::CONNECTION_RESPONSE),
                    connection_request: None,
                    connection_response: Some(OfflineConnectionResponseFrame {
                        status: Some(0),
                        handshake_data: None,
                        response: Some(1),
                    }),
                    payload_transfer: None,
                    keep_alive: None,
                    disconnection: None,
                }),
            }
            .encode_to_vec();
            write_length_prefixed(&mut cli, &cresp).await.unwrap();
            let _srv_cresp = read_length_prefixed(&mut cli).await.unwrap();

            // 4. PairedKeyEncryption
            let pke = SharingFrame {
                version: Some(1),
                v1: Some(SharingV1Frame {
                    r#type: Some(sharing_frame_type::PAIRED_KEY_ENCRYPTION),
                    introduction: None,
                    connection_response: None,
                    paired_key_encryption: Some(PairedKeyEncryptionFrame {
                        signed_data: Some(vec![1, 2, 3]),
                        secret_id_hash: Some(vec![4, 5]),
                        optional_signed_data: None,
                    }),
                    paired_key_result: None,
                }),
            }
            .encode_to_vec();
            send_plain_qs_bytes(&mut cli, &mut c_d2d, 1001, &pke).await;
            let _paired_res = read_length_prefixed(&mut cli).await.unwrap();
            let _paired_end = read_length_prefixed(&mut cli).await.unwrap();

            // 5. IntroductionFrame with 1 text + 1 file
            let intro = SharingFrame {
                version: Some(1),
                v1: Some(SharingV1Frame {
                    r#type: Some(sharing_frame_type::INTRODUCTION),
                    introduction: Some(IntroductionFrame {
                        file_metadata: vec![QuickShareFileMetadata {
                            name: Some("photo.jpg".to_string()),
                            r#type: Some(1),
                            payload_id: Some(2002),
                            size: Some(11),
                            mime_type: Some("image/jpeg".to_string()),
                            id: Some(1),
                        }],
                        text_metadata: vec![QuickShareTextMetadata {
                            r#type: Some(2),
                            text_title: Some("https://yunconnect.local".to_string()),
                            payload_id: Some(2003),
                            size: Some(17),
                        }],
                        use_case: Some(1),
                    }),
                    connection_response: None,
                    paired_key_encryption: None,
                    paired_key_result: None,
                }),
            }
            .encode_to_vec();
            send_plain_qs_bytes(&mut cli, &mut c_d2d, 1002, &intro).await;
            let _intro_accept_data = read_length_prefixed(&mut cli).await.unwrap();
            let _intro_accept_last = read_length_prefixed(&mut cli).await.unwrap();

            // 6. Send file payload 2002 + text payload 2003
            send_plain_qs_payload(&mut cli, &mut c_d2d, 2002, 2, b"JPEG_BYTES!").await;
            send_plain_qs_payload(&mut cli, &mut c_d2d, 2003, 1, b"https://yunconnect.local").await;

            srv_task.await.unwrap();
            let events = drain_events_json();
            assert!(events.contains("\"source\":\"quickshare\""));
            assert!(events.contains("Pixel 8"));
            assert!(events.contains("photo.jpg"));
            assert!(events.contains("https://yunconnect.local"));
            let _ = tokio::fs::remove_dir_all(tmp).await;
        });
    }

    async fn send_plain_qs_bytes(
        sock: &mut tokio::net::TcpStream,
        d2d: &mut D2DSession,
        pid: i64,
        bytes: &[u8],
    ) {
        send_plain_qs_payload(sock, d2d, pid, 1, bytes).await;
    }

    async fn send_plain_qs_payload(
        sock: &mut tokio::net::TcpStream,
        d2d: &mut D2DSession,
        pid: i64,
        ptype: i32,
        bytes: &[u8],
    ) {
        let f1 = OfflineFrame {
            version: Some(1),
            v1: Some(OfflineV1Frame {
                r#type: Some(offline_frame_type::PAYLOAD_TRANSFER),
                connection_request: None,
                connection_response: None,
                payload_transfer: Some(PayloadTransferFrame {
                    packet_type: Some(1),
                    payload_header: Some(PayloadHeader {
                        id: Some(pid),
                        r#type: Some(ptype),
                        total_size: Some(bytes.len() as i64),
                        is_sensitive: Some(false),
                        file_name: None,
                        parent_folder: None,
                    }),
                    payload_chunk: Some(PayloadChunk {
                        offset: Some(0),
                        flags: Some(0),
                        body: Some(bytes.to_vec()),
                    }),
                }),
                keep_alive: None,
                disconnection: None,
            }),
        }
        .encode_to_vec();
        let enc1 = d2d.encrypt_frame(&f1).unwrap();
        write_length_prefixed(sock, &enc1).await.unwrap();

        let f2 = OfflineFrame {
            version: Some(1),
            v1: Some(OfflineV1Frame {
                r#type: Some(offline_frame_type::PAYLOAD_TRANSFER),
                connection_request: None,
                connection_response: None,
                payload_transfer: Some(PayloadTransferFrame {
                    packet_type: Some(1),
                    payload_header: Some(PayloadHeader {
                        id: Some(pid),
                        r#type: Some(ptype),
                        total_size: Some(bytes.len() as i64),
                        is_sensitive: Some(false),
                        file_name: None,
                        parent_folder: None,
                    }),
                    payload_chunk: Some(PayloadChunk {
                        offset: Some(bytes.len() as i64),
                        flags: Some(1),
                        body: Some(Vec::new()),
                    }),
                }),
                keep_alive: None,
                disconnection: None,
            }),
        }
        .encode_to_vec();
        let enc2 = d2d.encrypt_frame(&f2).unwrap();
        write_length_prefixed(sock, &enc2).await.unwrap();
    }

    #[test]
    fn web_drop_receives_file_and_text() {
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let tmp = std::env::temp_dir().join(format!("wd_test_{}", uuid::Uuid::new_v4()));
            tokio::fs::create_dir_all(&tmp).await.unwrap();
            let port = start_web_drop(
                &tokio::runtime::Handle::current(),
                0,
                "YunTest".to_string(),
                tmp.to_string_lossy().to_string(),
                true,
            )
            .await
            .unwrap();

            // POST /api/web-upload
            let mut s1 = tokio::net::TcpStream::connect(("127.0.0.1", port))
                .await
                .unwrap();
            let payload = b"Safari Web Drop Content 123";
            let req = format!(
                "POST /api/web-upload?name=note.txt&mime=text/plain HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nContent-Length: {}\r\n\r\n",
                payload.len()
            );
            s1.write_all(req.as_bytes()).await.unwrap();
            s1.write_all(payload).await.unwrap();
            let mut resp = Vec::new();
            s1.read_to_end(&mut resp).await.unwrap();
            assert!(String::from_utf8_lossy(&resp).contains("200 OK"));

            // GET /
            let mut s2 = tokio::net::TcpStream::connect(("127.0.0.1", port))
                .await
                .unwrap();
            s2.write_all(b"GET / HTTP/1.1\r\nHost: localhost\r\n\r\n")
                .await
                .unwrap();
            let mut html = Vec::new();
            s2.read_to_end(&mut html).await.unwrap();
            assert!(String::from_utf8_lossy(&html).contains("YunConnect Web Drop"));

            stop_web_drop().await;
            let events = drain_events_json();
            assert!(events.contains("note.txt"));
            assert!(events.contains("\"source\":\"webdrop\""));
            let _ = tokio::fs::remove_dir_all(tmp).await;
        });
    }

    #[test]
    fn https_loopback_pinned_transfer_works() {
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let cert_dir = std::env::temp_dir().join(format!("https_test_{}", uuid::Uuid::new_v4()));
            tokio::fs::create_dir_all(&cert_dir).await.unwrap();

            // Sinh chứng chỉ tự ký bằng openssl CLI có sẵn trên macOS/Linux chỉ cho test.
            let cert_path = cert_dir.join("cert.pem");
            let key_path = cert_dir.join("key.pem");
            let status = std::process::Command::new("openssl")
                .args([
                    "req",
                    "-x509",
                    "-newkey",
                    "ec",
                    "-pkeyopt",
                    "ec_paramgen_curve:prime256v1",
                    "-pkeyopt",
                    "ec_param_enc:named_curve",
                    "-addext",
                    "basicConstraints=CA:FALSE",
                    "-keyout",
                    key_path.to_str().unwrap(),
                    "-out",
                    cert_path.to_str().unwrap(),
                    "-days",
                    "30",
                    "-nodes",
                    "-subj",
                    "/CN=YunTest",
                ])
                .output()
                .expect("openssl required for loopback test");
            assert!(status.status.success());

            let cert_pem = std::fs::read_to_string(&cert_path).unwrap();
            let key_pem = std::fs::read_to_string(&key_path).unwrap();
            let b64: String = cert_pem
                .lines()
                .filter(|l| !l.starts_with("-----") && !l.trim().is_empty())
                .collect();
            use base64::Engine as _;
            let der = base64::engine::general_purpose::STANDARD.decode(b64).unwrap();
            let fp = fingerprint_from_der(&der);

            let recv_dir = cert_dir.join("recv");
            tokio::fs::create_dir_all(&recv_dir).await.unwrap();
            let port = start_https_server(
                &tokio::runtime::Handle::current(),
                &cert_pem,
                &key_pem,
                SelfDeviceConfig {
                    alias: "ReceiverRust".to_string(),
                    device_type: "desktop".to_string(),
                    fingerprint: fp.clone(),
                    port: 0,
                    protocol_version: "1".to_string(),
                    auto_accept: true,
                    temp_root: recv_dir.to_string_lossy().to_string(),
                },
            )
            .await
            .unwrap();

            let src_file = cert_dir.join("big_sample.bin");
            let mut f = std::fs::File::create(&src_file).unwrap();
            let chunk = vec![0x5Au8; 1024 * 1024];
            f.write_all(&chunk).unwrap();

            let self_peer = PeerSummary {
                alias: "SenderRust".to_string(),
                device_type: "desktop".to_string(),
                fingerprint: fp.clone(),
                port,
                ip: None,
                protocol_version: "1".to_string(),
            };
            let target_peer = PeerSummary {
                alias: "ReceiverRust".to_string(),
                device_type: "desktop".to_string(),
                fingerprint: fp,
                port,
                ip: Some("127.0.0.1".to_string()),
                protocol_version: "1".to_string(),
            };
            let ok = execute_send_job_for_test(SendJobInput {
                self_info: self_peer,
                target: target_peer,
                items: vec![
                    SendJobItem {
                        metadata: ItemSummary {
                            id: "f1".to_string(),
                            file_name: "big_sample.bin".to_string(),
                            relative_path: "big_sample.bin".to_string(),
                            size: chunk.len() as u64,
                            mime_type: "application/octet-stream".to_string(),
                            is_text: false,
                            preview: None,
                        },
                        local_path: Some(src_file.to_string_lossy().to_string()),
                        text_content: None,
                    },
                    SendJobItem {
                        metadata: ItemSummary {
                            id: "t1".to_string(),
                            file_name: "text.txt".to_string(),
                            relative_path: "text.txt".to_string(),
                            size: "Xin chào 🚀".len() as u64,
                            mime_type: "text/plain".to_string(),
                            is_text: true,
                            preview: Some("Xin chào 🚀".to_string()),
                        },
                        local_path: None,
                        text_content: Some("Xin chào 🚀".to_string()),
                    },
                ],
            })
            .await;
            assert!(ok);

            stop_https_server().await;
            let events = drain_events_json();
            assert!(events.contains("big_sample.bin"));
            assert!(events.contains("Xin chào 🚀"));

            // Kiểm tra TLS fingerprint mismatch phải bị từ chối tuyệt đối.
            let bad_port = start_https_server(
                &tokio::runtime::Handle::current(),
                &cert_pem,
                &key_pem,
                SelfDeviceConfig {
                    alias: "ReceiverRust".to_string(),
                    device_type: "desktop".to_string(),
                    fingerprint: "0".repeat(64),
                    port: 0,
                    protocol_version: "1".to_string(),
                    auto_accept: true,
                    temp_root: recv_dir.to_string_lossy().to_string(),
                },
            )
            .await
            .unwrap();
            let bad_res = execute_send_job_for_test(SendJobInput {
                self_info: PeerSummary {
                    alias: "SenderRust".to_string(),
                    device_type: "desktop".to_string(),
                    fingerprint: "1".repeat(64),
                    port: bad_port,
                    ip: None,
                    protocol_version: "1".to_string(),
                },
                target: PeerSummary {
                    alias: "ReceiverRust".to_string(),
                    device_type: "desktop".to_string(),
                    fingerprint: "0".repeat(64),
                    port: bad_port,
                    ip: Some("127.0.0.1".to_string()),
                    protocol_version: "1".to_string(),
                },
                items: vec![SendJobItem {
                    metadata: ItemSummary {
                        id: "t_bad".to_string(),
                        file_name: "text.txt".to_string(),
                        relative_path: "text.txt".to_string(),
                        size: 3,
                        mime_type: "text/plain".to_string(),
                        is_text: true,
                        preview: Some("abc".to_string()),
                    },
                    local_path: None,
                    text_content: Some("abc".to_string()),
                }],
            })
            .await;
            assert!(!bad_res);
            stop_https_server().await;
            let _ = tokio::fs::remove_dir_all(cert_dir).await;
        });
    }
}
