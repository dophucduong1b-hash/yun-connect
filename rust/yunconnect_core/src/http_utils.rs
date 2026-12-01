use std::collections::HashMap;
use tokio::io::{AsyncRead, AsyncReadExt};

/// Kết quả đọc dòng đầu + headers của một HTTP/1.1 request (trên kết nối Keep-Alive).
#[derive(Debug, Clone)]
pub struct ParsedHttpHead {
    pub method: String,
    pub path: String,
    pub query: HashMap<String, String>,
    pub headers: HashMap<String, String>,
    pub content_length: Option<u64>,
    pub is_chunked: bool,
    pub connection_close: bool,
    pub leftover: Vec<u8>,
}

const MAX_HEADER_BYTES: usize = 64 * 1024;

pub async fn read_http_head<S: AsyncRead + Unpin>(
    stream: &mut S,
) -> Result<Option<ParsedHttpHead>, String> {
    let mut buf = Vec::with_capacity(4096);
    let mut temp = [0u8; 4096];

    let header_end = loop {
        if let Some(pos) = find_double_crlf(&buf) {
            break pos;
        }
        if buf.len() >= MAX_HEADER_BYTES {
            return Err("HTTP header too large".to_string());
        }
        let n = stream
            .read(&mut temp)
            .await
            .map_err(|e| format!("Read error: {e}"))?;
        if n == 0 {
            if buf.is_empty() {
                return Ok(None);
            }
            return Err("Unexpected EOF while reading HTTP headers".to_string());
        }
        buf.extend_from_slice(&temp[..n]);
    };

    let head_bytes = &buf[..header_end];
    let leftover = buf[header_end + 4..].to_vec();
    let head_str = std::str::from_utf8(head_bytes)
        .map_err(|_| "HTTP headers contain invalid UTF-8".to_string())?;

    let mut lines = head_str.split("\r\n");
    let request_line = lines.next().ok_or_else(|| "Missing request line".to_string())?;
    let mut parts = request_line.split_whitespace();
    let method = parts
        .next()
        .ok_or_else(|| "Missing HTTP method".to_string())?
        .to_ascii_uppercase();
    let target = parts
        .next()
        .ok_or_else(|| "Missing HTTP target".to_string())?;

    let (raw_path, raw_query) = match target.split_once('?') {
        Some((p, q)) => (p, Some(q)),
        None => (target, None),
    };
    let path = percent_encoding::percent_decode_str(raw_path)
        .decode_utf8_lossy()
        .to_string();
    let mut query = HashMap::new();
    if let Some(q) = raw_query {
        for pair in q.split('&') {
            if pair.is_empty() {
                continue;
            }
            let (k, v) = pair.split_once('=').unwrap_or((pair, ""));
            let k_dec = percent_encoding::percent_decode_str(k)
                .decode_utf8_lossy()
                .to_string();
            let v_dec = percent_encoding::percent_decode_str(v)
                .decode_utf8_lossy()
                .to_string();
            query.insert(k_dec, v_dec);
        }
    }

    let mut headers = HashMap::new();
    for line in lines {
        if line.is_empty() {
            continue;
        }
        if let Some((k, v)) = line.split_once(':') {
            headers.insert(k.trim().to_ascii_lowercase(), v.trim().to_string());
        }
    }

    let content_length = headers
        .get("content-length")
        .and_then(|v| v.parse::<u64>().ok());
    let is_chunked = headers
        .get("transfer-encoding")
        .map(|v| v.to_ascii_lowercase().contains("chunked"))
        .unwrap_or(false);
    let connection_close = headers
        .get("connection")
        .map(|v| v.eq_ignore_ascii_case("close"))
        .unwrap_or(false);

    Ok(Some(ParsedHttpHead {
        method,
        path,
        query,
        headers,
        content_length,
        is_chunked,
        connection_close,
        leftover,
    }))
}

/// Reader đọc đúng giới hạn `Content-Length` hoặc `Transfer-Encoding: chunked` từ stream + buffer dư.
pub async fn read_body_bounded<S: AsyncRead + Unpin>(
    stream: &mut S,
    head: &ParsedHttpHead,
    max_bytes: usize,
) -> Result<(Vec<u8>, Vec<u8>), String> {
    if head.is_chunked {
        let mut cursor = ChunkedBodyReader::new(head.leftover.clone());
        let mut out = Vec::new();
        while let Some(chunk) = cursor.next_chunk(stream).await? {
            if out.len() + chunk.len() > max_bytes {
                return Err(format!("Body exceeds {max_bytes} bytes"));
            }
            out.extend_from_slice(&chunk);
        }
        return Ok((out, cursor.into_leftover()));
    }

    let len = head.content_length.unwrap_or(0) as usize;
    if len > max_bytes {
        return Err(format!("Body exceeds {max_bytes} bytes"));
    }
    let mut out = Vec::with_capacity(len);
    let take_from_leftover = head.leftover.len().min(len);
    out.extend_from_slice(&head.leftover[..take_from_leftover]);
    let trailing = head.leftover[take_from_leftover..].to_vec();

    while out.len() < len {
        let remaining = len - out.len();
        let mut buf = vec![0u8; remaining.min(64 * 1024)];
        let n = stream
            .read(&mut buf)
            .await
            .map_err(|e| format!("Read body error: {e}"))?;
        if n == 0 {
            return Err("Unexpected EOF reading body".to_string());
        }
        out.extend_from_slice(&buf[..n]);
    }
    Ok((out, trailing))
}

pub struct ChunkedBodyReader {
    buf: Vec<u8>,
    done: bool,
}

impl ChunkedBodyReader {
    pub fn new(leftover: Vec<u8>) -> Self {
        Self {
            buf: leftover,
            done: false,
        }
    }

    pub async fn next_chunk<S: AsyncRead + Unpin>(
        &mut self,
        stream: &mut S,
    ) -> Result<Option<Vec<u8>>, String> {
        if self.done {
            return Ok(None);
        }
        let mut temp = [0u8; 64 * 1024];
        let line_end = loop {
            if let Some(pos) = find_crlf(&self.buf) {
                break pos;
            }
            if self.buf.len() > 4096 {
                return Err("Chunk size line too long".to_string());
            }
            let n = stream
                .read(&mut temp)
                .await
                .map_err(|e| format!("Chunk header read error: {e}"))?;
            if n == 0 {
                return Err("Unexpected EOF before chunk header".to_string());
            }
            self.buf.extend_from_slice(&temp[..n]);
        };

        let size_line = std::str::from_utf8(&self.buf[..line_end])
            .map_err(|_| "Invalid UTF-8 in chunk size".to_string())?;
        let hex_part = size_line.split(';').next().unwrap_or("").trim();
        let chunk_len = usize::from_str_radix(hex_part, 16)
            .map_err(|_| format!("Invalid chunk size: {hex_part}"))?;
        self.buf.drain(..line_end + 2);

        if chunk_len == 0 {
            // Đọc nốt `\r\n` kết thúc chunk 0 (hoặc trailers tới `\r\n`).
            loop {
                if self.buf.starts_with(b"\r\n") {
                    self.buf.drain(..2);
                    break;
                }
                if let Some(pos) = find_double_crlf(&self.buf) {
                    self.buf.drain(..pos + 4);
                    break;
                }
                let n = stream
                    .read(&mut temp)
                    .await
                    .map_err(|e| format!("Trailer read error: {e}"))?;
                if n == 0 {
                    break;
                }
                self.buf.extend_from_slice(&temp[..n]);
            }
            self.done = true;
            return Ok(None);
        }

        let need = chunk_len + 2;
        while self.buf.len() < need {
            let n = stream
                .read(&mut temp)
                .await
                .map_err(|e| format!("Chunk payload read error: {e}"))?;
            if n == 0 {
                return Err("Unexpected EOF mid-chunk".to_string());
            }
            self.buf.extend_from_slice(&temp[..n]);
        }

        let data = self.buf[..chunk_len].to_vec();
        if &self.buf[chunk_len..chunk_len + 2] != b"\r\n" {
            return Err("Missing CRLF after chunk body".to_string());
        }
        self.buf.drain(..need);
        Ok(Some(data))
    }

    pub fn into_leftover(self) -> Vec<u8> {
        self.buf
    }
}

pub fn find_crlf(hay: &[u8]) -> Option<usize> {
    hay.windows(2).position(|w| w == b"\r\n")
}

pub fn find_double_crlf(hay: &[u8]) -> Option<usize> {
    hay.windows(4).position(|w| w == b"\r\n\r\n")
}

/// Làm sạch tên file đơn, loại bỏ ký tự điều khiển và path traversal.
pub fn sanitize_file_name(raw: &str) -> String {
    let mut cleaned: String = raw
        .trim()
        .chars()
        .map(|c| {
            if c.is_control() || matches!(c, '<' | '>' | ':' | '"' | '/' | '\\' | '|' | '?' | '*') {
                '_'
            } else {
                c
            }
        })
        .collect();
    cleaned = cleaned.trim_matches('.').trim().to_string();
    if cleaned.is_empty() || cleaned == "." || cleaned == ".." {
        "file".to_string()
    } else if cleaned.chars().count() > 180 {
        cleaned.chars().take(180).collect()
    } else {
        cleaned
    }
}

pub fn sanitize_relative_path(raw: &str, fallback_file_name: &str) -> String {
    let mut segments: Vec<String> = Vec::new();
    for seg in raw.replace('\\', "/").split('/') {
        let trimmed = seg.trim();
        if trimmed.is_empty() || trimmed == "." || trimmed == ".." {
            continue;
        }
        segments.push(sanitize_file_name(trimmed));
    }
    if segments.is_empty() {
        sanitize_file_name(fallback_file_name)
    } else {
        segments.join("/")
    }
}

pub fn constant_time_eq(a: &str, b: &str) -> bool {
    if a.len() != b.len() {
        return false;
    }
    let mut diff = 0u8;
    for (x, y) in a.as_bytes().iter().zip(b.as_bytes().iter()) {
        diff |= x ^ y;
    }
    diff == 0
}
