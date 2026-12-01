# Giao thức YunConnect (v1)

Tài liệu mô tả giao thức truyền thông nội bộ qua mạng LAN của **YunConnect** (tham khảo kiến trúc LocalSend v2, nhưng **không tương thích** và tách riêng cổng/multicast để tránh xung đột).

## 1. Mô hình bảo mật & riêng tư

- **Mã hóa đầu cuối trên LAN (HTTPS/TLS):** Mọi kết nối HTTP đều chạy qua TLS (`HttpServer.bindSecure`). Không sử dụng HTTP thuần.
- **Chứng chỉ tự ký riêng của thiết bị:** Ở lần chạy đầu tiên, mỗi thiết bị tự sinh cặp khóa (ưu tiên EC P-256, dự phòng RSA 2048) và chứng chỉ X.509 tự ký, lưu trong vùng lưu trữ bảo mật của hệ điều hành (`Keychain`, `Android Keystore`, `Windows DPAPI`).
- **Định danh bằng Fingerprint SHA-256:** Định danh duy nhất của thiết bị là chuỗi hex thường 64 ký tự (`^[0-9a-f]{64}$`) tính bằng `SHA-256(DER(cert))`.
  - Hiển thị rút gọn cho người dùng: 8 ký tự hex đầu viết hoa dạng `XXXX-XXXX` (`shortCode`).
  - Khi kết nối tới một thiết bị, client luôn kiểm tra fingerprint của chứng chỉ TLS thực tế trong quá trình bắt tay phải khớp với `fingerprint` khai báo trong `/api/v1/info` (và trong gói multicast nếu có).
- **Xác thực thiết bị:** Giai đoạn 1 chỉ xác thực server (pinning fingerprint SHA-256 của chứng chỉ TLS). mTLS không khả thi với `dart:io` vì `HttpServer` không hỗ trợ callback chấp nhận chứng chỉ client tự ký (`badClientCertificateCallback`); ở Giai đoạn 4 sẽ xác thực người gửi bằng chữ ký challenge (người gửi ký nonce bằng khóa riêng, người nhận kiểm tra chữ ký bằng public key trong chứng chỉ), kèm pinning danh sách thiết bị tin cậy và cảnh báo đổi fingerprint.
- **Không internet / không telemetry:** Ứng dụng không gửi bất kỳ dữ liệu nào ra ngoài mạng LAN.

---

## 2. Discovery qua UDP Multicast (Giai đoạn 1)

- **Nhóm multicast:** `224.0.0.168`
- **Cổng UDP mặc định:** `53318`
- **Gói tin JSON (UTF-8):**

```json
{
  "type": "announce",
  "alias": "MacBook cua Toi",
  "deviceType": "desktop",
  "fingerprint": "a3f1...64_hex_chars...",
  "port": 53318,
  "protocolVersion": "1"
}
```

| Trường | Kiểu | Ràng buộc |
|---|---|---|
| `type` | `string` | `"announce"` hoặc `"reply"` |
| `alias` | `string` | 1..64 ký tự, không rỗng |
| `deviceType` | `string` | `"mobile"`, `"desktop"` hoặc `"unknown"` |
| `fingerprint` | `string` | Đúng 64 ký tự hex chữ thường (`^[0-9a-f]{64}$`) |
| `port` | `int` | `1..65535` |
| `protocolVersion` | `string` | Chuỗi không rỗng (hiện tại `"1"`) |

**Quy tắc xử lý:**
1. Khi khởi động, thiết bị gửi gói `"announce"` tại các mốc `0s`, `1s`, `3s`.
2. Khi nhận được gói có `fingerprint` khác chính mình, thiết bị dùng `senderIp` và `port` trong gói để gọi `GET /api/v1/info` qua HTTPS, kiểm tra chứng chỉ TLS thực tế khớp `fingerprint`.
3. Chỉ trả lời bằng gói `"reply"` khi nhận được `"announce"`. Không trả lời gói `"reply"`.

---

## 3. REST API qua HTTPS

Mặc định lắng nghe ở cổng `53318` (`0.0.0.0:53318`). Mọi phản hồi dùng `Content-Type: application/json; charset=utf-8` (trừ stream upload/download nhị phân ở các giai đoạn sau).

### 3.1. `GET /api/v1/info` (Giai đoạn 1)

Trả thông tin định danh của thiết bị nhận.

**Response `200 OK`:**
```json
{
  "alias": "MacBook cua Toi",
  "deviceType": "desktop",
  "fingerprint": "a3f1...64_hex_chars...",
  "port": 53318,
  "protocolVersion": "1"
}
```

---

### 3.2. Các endpoint dự kiến (Giai đoạn 2+)

- `POST /api/v1/register` *(giai đoạn 2+)* — Bắt tay/đăng ký phiên giữa hai thiết bị.
- `POST /api/v1/prepare-upload` *(giai đoạn 2+)* — Người gửi gửi danh sách metadata file/text; người nhận hiện popup xác nhận (hoặc kiểm tra auto-accept/PIN) và trả `sessionId` + các `token` một lần.
- `POST /api/v1/upload?sessionId=...&fileId=...&token=...` *(giai đoạn 2+)* — Stream nội dung file nhị phân lên máy nhận (không nạp toàn bộ vào RAM).
- `POST /api/v1/cancel?sessionId=...` *(giai đoạn 3+)* — Hủy phiên truyền đang diễn ra và xóa file tạm.

### 3.3. Mã lỗi chuẩn (Giai đoạn 2+)

| HTTP Status | Ý nghĩa |
|---|---|
| `400 Bad Request` | Payload JSON sai schema, tên file không hợp lệ |
| `401 Unauthorized` | Sai mã PIN hoặc token phiên không hợp lệ / hết hạn |
| `403 Forbidden` | Người nhận từ chối yêu cầu hoặc fingerprint bị chặn |
| `404 Not Found` | Endpoint hoặc `sessionId` / `fileId` không tồn tại |
| `405 Method Not Allowed` | Sai phương thức HTTP |
| `409 Conflict` | Thiết bị nhận đang bận hoặc trạng thái phiên xung đột |
| `429 Too Many Requests` | Nhập sai PIN quá số lần cho phép (rate limiting) |
| `500 Internal Server Error` | Lỗi nội bộ máy chủ `{"error":"internal"}` |
