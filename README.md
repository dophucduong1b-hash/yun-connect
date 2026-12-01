# YunConnect — Chia sẻ file nội bộ qua LAN (ưu tiên riêng tư)

Ứng dụng chia sẻ file/tài liệu qua Wi-Fi/LAN hoạt động **100% offline**, không tài khoản, không cloud, không telemetry.

> **Trạng thái hiện tại:** Đã hoàn thành **Giai đoạn 1** (khung project, chứng chỉ tự ký TLS, HTTPS server `/api/v1/info`, tìm thiết bị qua UDP multicast + quét subnet `/24` + nhập IP thủ công, giao diện 3 tab cơ bản).

## Cấu trúc thư mục chính

```text
lan_share/
├── lib/
│   ├── core/          # Hằng số, lỗi giao thức, logger (tắt mặc định khi release)
│   ├── models/        # DeviceInfo, DeviceType, MulticastMessage
│   ├── services/      # Thuần Dart (trừ SecureKeyValueStore & SettingsRepo)
│   │   ├── crypto/    # Sinh/lưu chứng chỉ X.509 & fingerprint SHA-256
│   │   ├── server/    # HTTPS server + router + /api/v1/info
│   │   ├── client/    # HTTPS client + kiểm tra fingerprint
│   │   ├── discovery/ # UDP multicast, quét subnet /24, Android MulticastLock
│   │   └── storage/   # KeyValueStore & SharedPreferences
│   ├── providers/     # Riverpod state management
│   ├── ui/            # 3 tab: Nhận, Gửi, Cài đặt (Material 3, vi/en)
│   └── l10n/          # File dịch app_vi.arb, app_en.arb
├── tool/              # serve_info.dart: chạy CLI test không cần GUI
├── docs/PROTOCOL.md   # Mô tả chi tiết giao thức và bảo mật
└── test/              # Unit test & integration test socket thật
```

## 1. Cài đặt môi trường Flutter (macOS)

Flutter SDK có thể được clone về `~/development/flutter`. Nếu terminal chưa nhận lệnh `flutter`, chạy lệnh sau để thêm vào PATH:

```bash
echo 'export PATH="$HOME/development/flutter/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
```

Kiểm tra cài đặt và tắt telemetry:

```bash
flutter --version
flutter config --no-analytics
dart --disable-analytics
flutter doctor
```

## 2. Cài đặt dependencies & chạy test

```bash
cd /Users/zyz/.gemini/antigravity/scratch/YunConnect
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
```

## 3. Chạy thử không cần Xcode (chế độ CLI)

Khi máy chưa cài Xcode (chưa build được app macOS GUI), bạn vẫn có thể chạy thử HTTPS server + Multicast discovery bằng công cụ CLI thuần Dart:

Terminal 1 (máy A):
```bash
dart run tool/serve_info.dart 53318 MayA
```

Terminal 2 (máy B / test multicast cục bộ trên cùng máy):
```bash
dart run tool/serve_info.dart 53320 MayB
```

Kiểm tra endpoint `/api/v1/info` bằng `curl` và đối chiếu fingerprint bằng `openssl`:

```bash
curl -sk https://127.0.0.1:53318/api/v1/info

openssl s_client -connect 127.0.0.1:53318 </dev/null 2>/dev/null \
  | openssl x509 -noout -fingerprint -sha256
```
*(Bỏ dấu `:` và đổi sang chữ thường trên kết quả của `openssl` sẽ khớp hoàn toàn với trường `fingerprint` trong JSON.)*

## 4. Chạy app GUI (khi có đủ SDK)

- **macOS** (yêu cầu cài đủ **Xcode** từ App Store và CocoaPods):
  ```bash
  flutter run -d macos
  ```
- **Android** (yêu cầu Android Studio / Android SDK + cmdline-tools):
  ```bash
  flutter run -d android
  ```
- **Windows** (chỉ build/chạy được trên máy Windows):
  ```powershell
  flutter run -d windows
  ```

## 5. Đóng gói cài đặt (.apk, .dmg, .exe)

Các file thành phẩm được xuất vào thư mục `dist/` (đã nằm trong `.gitignore`):

- **Android (`.apk`)** — build trực tiếp trên macOS/Windows/Linux có Flutter + Android SDK:
  ```bash
  bash scripts/build_android.sh
  ```
  *(Bản APK ký bằng debug key mặc định để cài thử sideload.)*

- **macOS (`.dmg`)** — yêu cầu máy Mac đã cài đủ **Xcode** từ App Store:
  ```bash
  bash scripts/build_macos_dmg.sh
  ```
  *(App chưa ký Apple Developer nên khi mở lần đầu trên máy khác cần chuột phải → **Open**.)*

- **Windows (`.zip` & `.exe`)** — yêu cầu chạy trên máy **Windows** có Visual Studio (Desktop C++), khuyến nghị cài thêm **Inno Setup 6** để tạo file `YunConnect-Setup-<version>.exe` (tự mở firewall mạng Private):
  ```powershell
  powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1
  ```

## 6. Lưu ý mạng, Firewall & Multicast

- **Windows Firewall:** Lần đầu chạy app trên Windows, cần chọn **Allow access** cho mạng **Private** ở cổng TCP/UDP `53318`, nếu không thiết bị khác sẽ không quét hoặc kết nối được.
- **Android Multicast:** Android mặc định chặn gói UDP multicast để tiết kiệm pin. Project đã cấu hình sẵn quyền `CHANGE_WIFI_MULTICAST_STATE` và giữ `WifiManager.MulticastLock` trong `MainActivity.kt` khi discovery hoạt động. Lưu ý: Android Emulator thường không nhận multicast từ mạng Wi-Fi ngoài, cần dùng chức năng **Quét mạng** hoặc **Nhập IP**.
- **Router chặn Client Isolation / AP Isolation:** Một số Wi-Fi công cộng hoặc router kích hoạt chế độ cô lập thiết bị sẽ chặn giao tiếp giữa các máy trong cùng mạng.

## 7. Những gì chưa làm (dành cho các giai đoạn sau)

- **Giai đoạn 2:** Gửi/nhận 1 file qua `/prepare-upload` và `/upload` có popup xác nhận + thanh tiến độ.
- **Giai đoạn 3:** Gửi nhiều file song song, thư mục, gửi text nhanh, hủy giữa chừng, lịch sử truyền file.
- **Giai đoạn 4:** Pinning chứng chỉ thiết bị tin cậy, xác thực người gửi bằng chữ ký challenge (thay cho mTLS do giới hạn của `dart:io`), cảnh báo đổi fingerprint, khóa PIN + rate limiting, chế độ ẩn, kết nối bằng mã QR.
- **Giai đoạn 5:** Hoàn thiện UI, cài đặt nâng cao (thư mục lưu, port, dark mode), đóng gói `.exe` và `.apk`.
