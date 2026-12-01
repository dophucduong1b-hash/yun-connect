import 'dart:io';

import '../../../models/device_info.dart';
import '../router.dart';

/// Xử lý endpoint GET /api/v1/info trả thông tin định danh của thiết bị.
RouteHandler buildInfoHandler(DeviceInfo Function() infoProvider) {
  return (HttpRequest request) async {
    final info = infoProvider();
    await MiniRouter.writeJson(
      request.response,
      HttpStatus.ok,
      info.toJson(),
    );
  };
}
