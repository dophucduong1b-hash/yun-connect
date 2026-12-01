import 'dart:async';
import 'dart:io';

import '../../core/constants.dart';
import '../../core/logger.dart';
import '../../models/device_info.dart';
import '../crypto/cert_service.dart';
import 'handlers/info_handler.dart';
import 'router.dart';

/// Máy chủ HTTPS nhúng chạy bằng `dart:io`.
class LanHttpsServer {
  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;

  bool get isRunning => _server != null;
  int? get port => _server?.port;

  /// Khởi động server HTTPS trên tất cả giao diện IPv4 tại [port] (hỗ trợ port 0 cho test).
  Future<int> start(
    DeviceIdentity identity,
    int port,
    DeviceInfo Function() infoProvider, {
    void Function(MiniRouter router)? configureExtraRoutes,
  }) async {
    await stop();

    final router = MiniRouter();
    router.get('${AppConstants.apiPrefix}/info', buildInfoHandler(infoProvider));
    configureExtraRoutes?.call(router);

    final context = identity.buildContext();
    // Giai đoạn 1 tắt requestClientCertificate (mTLS) vì dart:io không có callback phía server
    // để chấp nhận chứng chỉ client tự ký; đến Giai đoạn 4 sẽ xác thực người gửi bằng chữ ký challenge.
    final server = await HttpServer.bindSecure(
      InternetAddress.anyIPv4,
      port,
      context,
      requestClientCertificate: false,
    );

    _server = server;
    _subscription = server.listen(
      (HttpRequest request) async {
        try {
          await router.handle(request);
        } catch (e) {
          logDebug('Lỗi nội bộ khi xử lý request ${request.uri.path}: $e');
          try {
            await MiniRouter.writeJson(
              request.response,
              HttpStatus.internalServerError,
              {'error': 'internal'},
            );
          } catch (_) {
            // Bỏ qua nếu kết nối đã đóng trước khi ghi phản hồi.
          }
        }
      },
      onError: (Object error) {
        logDebug('Lỗi luồng HttpServer: $error');
      },
    );

    logDebug('Đã bật HTTPS server tại cổng ${server.port}');
    return server.port;
  }

  /// Tắt hẳn socket lắng nghe để giải phóng cổng ngay lập tức.
  Future<void> stop() async {
    final sub = _subscription;
    _subscription = null;
    await sub?.cancel();

    final srv = _server;
    _server = null;
    await srv?.close(force: true);
  }
}
