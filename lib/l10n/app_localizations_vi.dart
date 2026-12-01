// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appTitle => 'YunConnect';

  @override
  String get tabReceive => 'Nhận';

  @override
  String get tabSend => 'Gửi';

  @override
  String get tabHistory => 'Lịch sử';

  @override
  String get tabSettings => 'Cài đặt';

  @override
  String get shortCode => 'Mã đối chiếu';

  @override
  String get statusOn => 'Đang chạy';

  @override
  String get statusOff => 'Đã tắt';

  @override
  String get statusError => 'Lỗi';

  @override
  String serverPortHint(int port) {
    return 'Cổng $port đang bận hoặc bị chặn.';
  }

  @override
  String get noNetwork => 'Chưa có mạng LAN';

  @override
  String get fingerprintLabel => 'Fingerprint (SHA-256)';

  @override
  String get deviceInfoTitle => 'Thiết bị & Bảo mật';

  @override
  String get ipAddressLabel => 'Địa chỉ IP';

  @override
  String get copy => 'Sao chép';

  @override
  String get copied => 'Đã sao chép';

  @override
  String get paste => 'Dán';

  @override
  String get close => 'Đóng';

  @override
  String get refresh => 'Làm mới';

  @override
  String get enterIp => 'Nhập IP';

  @override
  String get scanning => 'Đang quét...';

  @override
  String get noDevicesFound => 'Chưa thấy thiết bị';

  @override
  String get noDevicesHint => 'Cùng Wi-Fi? Thử nhập IP';

  @override
  String get enterIpTitle => 'Thêm thiết bị';

  @override
  String get enterIpLabel => 'IP hoặc IP:port';

  @override
  String get invalidIp => 'IP hoặc cổng không hợp lệ';

  @override
  String get cancel => 'Hủy';

  @override
  String get connect => 'Kết nối';

  @override
  String get connecting => 'Đang kết nối...';

  @override
  String deviceAdded(String alias) {
    return 'Đã thêm $alias';
  }

  @override
  String get deviceUnreachable => 'Không kết nối được';

  @override
  String get fingerprintMismatch => 'Cảnh báo: fingerprint không khớp!';

  @override
  String get sourceMulticast => 'Multicast';

  @override
  String get sourceScan => 'Quét mạng';

  @override
  String get sourceManual => 'Thủ công';

  @override
  String get stage2Notice => 'Sẵn sàng gửi tệp.';

  @override
  String get aliasSetting => 'Tên thiết bị';

  @override
  String get editAlias => 'Đổi tên';

  @override
  String get save => 'Lưu';

  @override
  String get aliasSaved => 'Đã lưu tên thiết bị';

  @override
  String get aliasValidation => 'Cần dài từ 1 đến 64 ký tự.';

  @override
  String get portLabel => 'Cổng';

  @override
  String get securityLabel => 'Bảo mật';

  @override
  String get securityValue => 'Offline · HTTPS';

  @override
  String get loadingIdentity => 'Đang khởi tạo chứng chỉ...';

  @override
  String get identityError => 'Lỗi chứng chỉ bảo mật';

  @override
  String get retry => 'Thử lại';

  @override
  String get pickFiles => 'File';

  @override
  String get pickFolder => 'Thư mục';

  @override
  String get pickText => 'Văn bản';

  @override
  String get pickLink => 'Link';

  @override
  String get pickClipboard => 'Clipboard';

  @override
  String get clipboardEmpty => 'Clipboard trống';

  @override
  String get addedToQueue => 'Đã thêm — chạm thiết bị để gửi';

  @override
  String itemsCount(int count) {
    return '$count mục';
  }

  @override
  String moreDevices(int count) {
    return '+$count thiết bị khác';
  }

  @override
  String selectedCount(int count) {
    return 'Đã chọn $count';
  }

  @override
  String get clear => 'Xóa';

  @override
  String get sendTextTitle => 'Gửi văn bản';

  @override
  String get sendTextHint => 'Nhập hoặc dán nội dung';

  @override
  String get sendLinkTitle => 'Gửi liên kết';

  @override
  String get sendLinkHint => 'https://example.com';

  @override
  String get invalidLink => 'Nhập liên kết hợp lệ';

  @override
  String get add => 'Thêm';

  @override
  String get sendNow => 'Gửi ngay';

  @override
  String sendTo(String alias) {
    return 'Gửi tới $alias';
  }

  @override
  String get incomingTransfer => 'Yêu cầu nhận';

  @override
  String get accept => 'Chấp nhận';

  @override
  String get decline => 'Từ chối';

  @override
  String get waitingApproval => 'Đang chờ chấp nhận...';

  @override
  String get sending => 'Đang gửi';

  @override
  String get receiving => 'Đang nhận';

  @override
  String get transferCompleted => 'Hoàn tất';

  @override
  String get transferDeclined => 'Đã từ chối';

  @override
  String get transferCancelled => 'Đã hủy';

  @override
  String get transferFailed => 'Truyền thất bại';

  @override
  String get savedToDownloads => 'Đã lưu vào Download/YunConnect';

  @override
  String get done => 'Xong';

  @override
  String get receivedText => 'Văn bản đã nhận';

  @override
  String get folderEmpty => 'Thư mục trống';

  @override
  String get historyEmpty => 'Chưa có lịch sử truyền';

  @override
  String get filterAll => 'Tất cả';

  @override
  String get filterReceived => 'Đã nhận';

  @override
  String get filterSent => 'Đã gửi';

  @override
  String get clearHistory => 'Xóa lịch sử';

  @override
  String get clearHistoryConfirm => 'Xóa toàn bộ lịch sử truyền trên máy này?';

  @override
  String get delete => 'Xóa';

  @override
  String get justNow => 'Vừa xong';

  @override
  String minutesAgo(int count) {
    return '$count phút trước';
  }

  @override
  String hoursAgo(int count) {
    return '$count giờ trước';
  }

  @override
  String get readyToReceive => 'Sẵn sàng nhận';

  @override
  String get receiveAccept => 'Nhận';

  @override
  String get saveFolder => 'Thư mục lưu';

  @override
  String get autoAccept => 'Tự động nhận';

  @override
  String get visibleOnNetwork => 'Hiển thị trên mạng';

  @override
  String get appearance => 'Giao diện';

  @override
  String get themeAuto => 'Tự động';

  @override
  String get themeLight => 'Sáng';

  @override
  String get themeDark => 'Tối';

  @override
  String get sendingPanel => 'Đang gửi';

  @override
  String get waitingStatus => 'Đang chờ';

  @override
  String get openFolder => 'Mở trong thư mục';

  @override
  String get clipboardPickerTitle => 'Chọn từ Clipboard';

  @override
  String get clipboardPasteHint =>
      'Chạm vào đây để dán từ bàn phím hoặc Clipboard hệ thống';

  @override
  String get clipboardCurrentTag => 'Hiện tại';

  @override
  String get clipboardSelectPrompt =>
      'Chọn một hoặc nhiều mục bên dưới để gửi:';

  @override
  String get openWinClipboard => 'Mở Clipboard (Win+V)';

  @override
  String get dropFilesHint => 'Thả file hoặc nhiều file vào đây để gửi';

  @override
  String droppedAdded(int count) {
    return 'Đã thêm $count mục — chạm thiết bị để gửi';
  }

  @override
  String get resetDefaultFolder => 'Mặc định';

  @override
  String get pickCustomFolder => 'Chọn thư mục';

  @override
  String get yesterday => 'Hôm qua';

  @override
  String get sandboxClipboardHint =>
      'Tệp đang ở ngoài thư mục cho phép của macOS — hãy kéo thả thẳng vào app hoặc chọn qua nút File';

  @override
  String get quickShareLabel => 'Chia sẻ nhanh Android';

  @override
  String get quickShareDesc => 'Nhận trực tiếp từ Android Quick Share';

  @override
  String get webDropLabel => 'Web Drop (QR)';

  @override
  String get webDropDesc => 'Nhận từ iPhone/Mac qua Safari không cần cài app';

  @override
  String get webDropTitle => 'Web Drop · Quét mã QR';

  @override
  String get webDropSubtitle =>
      'Mở địa chỉ này trên iPhone, Mac hoặc trình duyệt cùng Wi-Fi để gửi file hoặc văn bản:';

  @override
  String get pinCodeLabel => 'Mã PIN';

  @override
  String get shareAirDrop => 'AirDrop';

  @override
  String get rustEngineActive => 'Lõi Rust tốc độ cao';

  @override
  String get dartEngineActive => 'Lõi Dart tiêu chuẩn';
}
