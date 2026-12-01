/// Các hằng số giao thức và mạng dùng chung cho YunConnect.
class AppConstants {
  AppConstants._();

  static const int defaultPort = 53318;
  static const int webDropDefaultPort = 53319;
  static const String appVersion = '2.0.0';
  static const String multicastGroup = '224.0.0.168';
  static const int multicastPort = 53318;
  static const String protocolVersion = '1';
  static const String apiPrefix = '/api/v1';

  /// Giới hạn đọc body phản hồi /info (64 KB) để tránh tốn bộ nhớ.
  static const int maxInfoBodyBytes = 64 * 1024;

  /// Giới hạn body JSON của /prepare-upload (2 MB) cho tối đa vài nghìn file metadata.
  static const int maxPrepareBodyBytes = 2 * 1024 * 1024;

  /// Số lượng mục tối đa trong một phiên gửi để chống lạm dụng tài nguyên.
  static const int maxTransferFiles = 5000;

  /// Thời gian tối đa chờ người nhận bấm Chấp nhận hoặc Từ chối.
  static const Duration prepareApprovalTimeout = Duration(seconds: 60);

  /// Thời gian chờ nhàn rỗi tối đa cho từng chunk khi stream dữ liệu file.
  static const Duration uploadIdleTimeout = Duration(seconds: 30);

  /// Tên app mặc định dùng khi không đọc được tên thiết bị.
  static const String appName = 'YunConnect';
}
