use once_cell::sync::Lazy;
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, VecDeque};
use std::sync::Mutex;
use tokio::sync::oneshot;

/// Nguồn phiên truyền: YunConnect HTTPS, Android Quick Share gốc, hoặc Web Drop qua trình duyệt.
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PeerSummary {
    pub alias: String,
    pub device_type: String,
    pub fingerprint: String,
    pub port: u16,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ip: Option<String>,
    pub protocol_version: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ItemSummary {
    pub id: String,
    pub file_name: String,
    pub relative_path: String,
    pub size: u64,
    pub mime_type: String,
    pub is_text: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub preview: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SavedTempItem {
    pub id: String,
    pub file_name: String,
    pub relative_path: String,
    pub mime_type: String,
    pub size: u64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub temp_path: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub text_content: Option<String>,
}

/// Sự kiện đẩy từ lõi Rust sang Flutter UI (đọc qua `yunconnect_poll_events`).
#[derive(Debug, Clone, Serialize)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum CoreEvent {
    IncomingRequest {
        #[serde(rename = "requestId")]
        request_id: String,
        source: String,
        #[serde(rename = "pinCode", skip_serializing_if = "Option::is_none")]
        pin_code: Option<String>,
        sender: PeerSummary,
        items: Vec<ItemSummary>,
        #[serde(rename = "totalBytes")]
        total_bytes: u64,
    },
    RequestDismissed {
        #[serde(rename = "requestId")]
        request_id: String,
    },
    TransferProgress {
        #[serde(rename = "sessionId")]
        session_id: String,
        direction: String,
        source: String,
        peer: PeerSummary,
        status: String,
        items: Vec<ItemSummary>,
        #[serde(rename = "currentFileName", skip_serializing_if = "Option::is_none")]
        current_file_name: Option<String>,
        #[serde(rename = "completedFiles")]
        completed_files: usize,
        #[serde(rename = "totalFiles")]
        total_files: usize,
        #[serde(rename = "transferredBytes")]
        transferred_bytes: u64,
        #[serde(rename = "totalBytes")]
        total_bytes: u64,
        #[serde(rename = "bytesPerSecond")]
        bytes_per_second: f64,
        #[serde(rename = "receivedTexts", default)]
        received_texts: Vec<String>,
        #[serde(rename = "savedTempItems", default)]
        saved_temp_items: Vec<SavedTempItem>,
        #[serde(rename = "errorMessage", skip_serializing_if = "Option::is_none")]
        error_message: Option<String>,
    },
}

const MAX_EVENT_QUEUE: usize = 512;

static EVENT_QUEUE: Lazy<Mutex<VecDeque<CoreEvent>>> =
    Lazy::new(|| Mutex::new(VecDeque::with_capacity(64)));

static PENDING_APPROVALS: Lazy<Mutex<HashMap<String, oneshot::Sender<bool>>>> =
    Lazy::new(|| Mutex::new(HashMap::new()));

pub fn push_event(event: CoreEvent) {
    if let Ok(mut q) = EVENT_QUEUE.lock() {
        while q.len() >= MAX_EVENT_QUEUE {
            q.pop_front();
        }
        q.push_back(event);
    }
}

pub fn drain_events_json() -> String {
    let drained: Vec<CoreEvent> = if let Ok(mut q) = EVENT_QUEUE.lock() {
        q.drain(..).collect()
    } else {
        Vec::new()
    };
    serde_json::to_string(&drained).unwrap_or_else(|_| "[]".to_string())
}

pub fn register_pending_approval(request_id: String) -> oneshot::Receiver<bool> {
    let (tx, rx) = oneshot::channel();
    if let Ok(mut map) = PENDING_APPROVALS.lock() {
        map.insert(request_id, tx);
    }
    rx
}

pub fn resolve_pending_approval(request_id: &str, accepted: bool) -> bool {
    if let Ok(mut map) = PENDING_APPROVALS.lock() {
        if let Some(tx) = map.remove(request_id) {
            let _ = tx.send(accepted);
            return true;
        }
    }
    false
}

pub fn remove_pending_approval(request_id: &str) {
    if let Ok(mut map) = PENDING_APPROVALS.lock() {
        map.remove(request_id);
    }
}
