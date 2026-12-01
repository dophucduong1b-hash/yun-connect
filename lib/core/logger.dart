import 'dart:developer' as dev;

/// Bộ ghi log đơn giản, thuần Dart (không import Flutter để chạy được cả trong test/CLI).
///
/// Quy tắc riêng tư: tuyệt đối KHÔNG log tên file, đường dẫn file hay nội dung dữ liệu
/// người dùng gửi/nhận. Chỉ dùng cho chẩn đoán lỗi kết nối/giao thức ở chế độ debug.
class AppLogger {
  AppLogger._();

  /// Trong `main.dart` sẽ gán `AppLogger.enabled = kDebugMode`.
  static bool enabled = false;

  static void log(String message, {String name = 'YunConnect'}) {
    if (!enabled) return;
    dev.log(message, name: name);
  }
}

/// Hàm tiện ích gọi nhanh để ghi log khi debug.
void logDebug(String message, {String name = 'YunConnect'}) {
  AppLogger.log(message, name: name);
}
