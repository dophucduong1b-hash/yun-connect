import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/core/constants.dart';
import 'package:yun_connect/core/errors.dart';
import 'package:yun_connect/models/device_info.dart';
import 'package:yun_connect/models/device_type.dart';
import 'package:yun_connect/services/client/api_client.dart';
import 'package:yun_connect/services/crypto/cert_service.dart';
import 'package:yun_connect/services/server/https_server.dart';
import 'package:yun_connect/services/storage/key_value_store.dart';

void main() {
  late LanHttpsServer server;
  late DeviceIdentity serverIdentity;
  late int port;

  setUp(() async {
    const certService = CertService();
    serverIdentity = await certService.loadOrCreate(InMemoryKeyValueStore());

    server = LanHttpsServer();
    port = await server.start(
      serverIdentity,
      0,
      () => DeviceInfo(
        alias: 'ServerTest',
        deviceType: DeviceType.desktop,
        fingerprint: serverIdentity.fingerprint,
        port: port,
        protocolVersion: AppConstants.protocolVersion,
      ),
    );
  });

  tearDown(() async {
    await server.stop();
  });

  test('fetchInfo trả đúng alias và fingerprint khi expectedFingerprint khớp',
      () async {
    final client = LanApiClient();
    final info = await client.fetchInfo(
      '127.0.0.1',
      port,
      expectedFingerprint: serverIdentity.fingerprint,
    );

    expect(info.alias, equals('ServerTest'));
    expect(info.fingerprint, equals(serverIdentity.fingerprint));
    expect(info.ip, equals('127.0.0.1'));
    expect(info.port, equals(port));
  });

  test('fetchInfo ném FingerprintMismatchException khi fingerprint sai',
      () async {
    final client = LanApiClient();
    final wrongFp = '0' * 64;

    await expectLater(
      client.fetchInfo('127.0.0.1', port, expectedFingerprint: wrongFp),
      throwsA(isA<FingerprintMismatchException>()),
    );
  });

  test('path lạ trả về mã HTTP 404 JSON', () async {
    final httpClient = HttpClient(
      context: SecurityContext(withTrustedRoots: false),
    )..badCertificateCallback = (_, _, _) => true;
    try {
      final request = await httpClient.getUrl(
        Uri.parse('https://127.0.0.1:$port/api/v1/unknown-endpoint'),
      );
      final response = await request.close();
      expect(response.statusCode, equals(HttpStatus.notFound));
    } finally {
      httpClient.close(force: true);
    }
  });
}
