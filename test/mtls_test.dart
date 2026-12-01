import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/core/constants.dart';
import 'package:yun_connect/models/device_info.dart';
import 'package:yun_connect/models/device_type.dart';
import 'package:yun_connect/services/crypto/cert_service.dart';
import 'package:yun_connect/services/server/https_server.dart';
import 'package:yun_connect/services/server/router.dart';
import 'package:yun_connect/services/storage/key_value_store.dart';

void main() {
  test('mTLS: server đọc được request.certificate khớp fingerprint của client',
      () async {
    const certService = CertService();
    final serverIdentity =
        await certService.loadOrCreate(InMemoryKeyValueStore());
    final clientIdentity =
        await certService.loadOrCreate(InMemoryKeyValueStore());

    String? observedClientFp;
    final server = LanHttpsServer();
    late int port;

    try {
      port = await server.start(
        serverIdentity,
        0,
        () => DeviceInfo(
          alias: 'MtlsServer',
          deviceType: DeviceType.desktop,
          fingerprint: serverIdentity.fingerprint,
          port: port,
          protocolVersion: AppConstants.protocolVersion,
        ),
        configureExtraRoutes: (router) {
          router.get('/api/v1/mtls-check', (request) async {
            final cert = request.certificate;
            if (cert != null) {
              observedClientFp = CertService.fingerprintFromDer(cert.der);
            }
            await MiniRouter.writeJson(
              request.response,
              HttpStatus.ok,
              {'hasCert': cert != null},
            );
          });
        },
      );

      final client = HttpClient(context: clientIdentity.buildContext())
        ..badCertificateCallback = (_, _, _) => true;
      try {
        final req = await client.getUrl(
          Uri.parse('https://127.0.0.1:$port/api/v1/mtls-check'),
        );
        final res = await req.close();
        await res.drain<void>();
        expect(res.statusCode, equals(HttpStatus.ok));
      } finally {
        client.close(force: true);
      }

      expect(observedClientFp, isNotNull);
      expect(observedClientFp, equals(clientIdentity.fingerprint));
    } finally {
      await server.stop();
    }
  },
      skip:
          'dart:io không hỗ trợ chấp nhận chứng chỉ client tự ký phía server (không có badClientCertificateCallback); xác thực người gửi sẽ làm ở giai đoạn 4 bằng chữ ký challenge');
}
