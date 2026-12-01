/// Lỗi định dạng hoặc vi phạm schema giao thức (JSON sai kiểu, thiếu trường...).
class ProtocolException implements Exception {
  final String message;
  const ProtocolException(this.message);

  @override
  String toString() => 'ProtocolException: $message';
}

/// Lỗi khi fingerprint chứng chỉ TLS thực tế không khớp với giá trị kỳ vọng.
class FingerprintMismatchException implements Exception {
  final String message;
  final String? expected;
  final String? actual;

  const FingerprintMismatchException(
    this.message, {
    this.expected,
    this.actual,
  });

  @override
  String toString() => 'FingerprintMismatchException: $message';
}

/// Lỗi không thể kết nối tới thiết bị đích (timeout, từ chối kết nối, mất mạng...).
class DeviceUnreachableException implements Exception {
  final String message;
  final Object? cause;

  const DeviceUnreachableException(this.message, {this.cause});

  @override
  String toString() => 'DeviceUnreachableException: $message';
}

/// Người nhận đã từ chối yêu cầu truyền file.
class TransferDeclinedException implements Exception {
  final String message;
  const TransferDeclinedException([this.message = 'Người nhận đã từ chối.']);

  @override
  String toString() => 'TransferDeclinedException: $message';
}

/// Phiên truyền đã bị hủy bởi người gửi hoặc người nhận.
class TransferCancelledException implements Exception {
  final String message;
  const TransferCancelledException([this.message = 'Phiên truyền đã bị hủy.']);

  @override
  String toString() => 'TransferCancelledException: $message';
}

/// Thiết bị nhận đang bận xử lý một phiên truyền khác.
class TransferBusyException implements Exception {
  final String message;
  const TransferBusyException([
    this.message = 'Thiết bị nhận đang bận một phiên truyền khác.',
  ]);

  @override
  String toString() => 'TransferBusyException: $message';
}

/// Dữ liệu nhận được không khớp kích thước hoặc mã băm SHA-256.
class IntegrityException implements Exception {
  final String message;
  const IntegrityException(this.message);

  @override
  String toString() => 'IntegrityException: $message';
}
