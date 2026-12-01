import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/core/constants.dart';
import 'package:yun_connect/models/device_info.dart';
import 'package:yun_connect/models/device_type.dart';
import 'package:yun_connect/services/client/api_client.dart';
import 'package:yun_connect/services/crypto/cert_service.dart';
import 'package:yun_connect/services/discovery/multicast_discovery.dart';
import 'package:yun_connect/services/server/https_server.dart';
import 'package:yun_connect/services/storage/key_value_store.dart';

void main() {
  test('hai instance multicast thấy nhau qua announce và reply', () async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    if (interfaces.isEmpty) {
      markTestSkipped('Môi trường không có network interface IPv4 cho multicast.');
      return;
    }

    const int testMulticastPort = 53399;
    const certService = CertService();
    final idA = await certService.loadOrCreate(InMemoryKeyValueStore());
    final idB = await certService.loadOrCreate(InMemoryKeyValueStore());

    final serverA = LanHttpsServer();
    final serverB = LanHttpsServer();
    MulticastDiscovery? discA;
    MulticastDiscovery? discB;
    StreamSubscription<DeviceInfo>? subA;
    StreamSubscription<DeviceInfo>? subB;

    try {
      late int portA;
      late int portB;

      DeviceInfo infoA() => DeviceInfo(
            alias: 'InstanceA',
            deviceType: DeviceType.desktop,
            fingerprint: idA.fingerprint,
            port: portA,
            protocolVersion: AppConstants.protocolVersion,
          );

      DeviceInfo infoB() => DeviceInfo(
            alias: 'InstanceB',
            deviceType: DeviceType.mobile,
            fingerprint: idB.fingerprint,
            port: portB,
            protocolVersion: AppConstants.protocolVersion,
          );

      portA = await serverA.start(idA, 0, infoA);
      portB = await serverB.start(idB, 0, infoB);

      discA = MulticastDiscovery(
        selfInfoProvider: infoA,
        apiClient: LanApiClient(),
        multicastPort: testMulticastPort,
      );
      discB = MulticastDiscovery(
        selfInfoProvider: infoB,
        apiClient: LanApiClient(),
        multicastPort: testMulticastPort,
      );

      final aSawB = Completer<DeviceInfo>();
      final bSawA = Completer<DeviceInfo>();

      subA = discA.devices.listen((d) {
        if (d.fingerprint == idB.fingerprint && !aSawB.isCompleted) {
          aSawB.complete(d);
        }
      });
      subB = discB.devices.listen((d) {
        if (d.fingerprint == idA.fingerprint && !bSawA.isCompleted) {
          bSawA.complete(d);
        }
      });

      try {
        await discB.start();
        await discA.start();
      } on SocketException catch (e) {
        markTestSkipped('Không mở được socket multicast trong môi trường test: $e');
        return;
      }

      final results = await Future.wait([
        bSawA.future.timeout(const Duration(seconds: 10)),
        aSawB.future.timeout(const Duration(seconds: 10)),
      ]);

      expect(results[0].alias, equals('InstanceA'));
      expect(results[1].alias, equals('InstanceB'));
    } finally {
      await subA?.cancel();
      await subB?.cancel();
      await discA?.dispose();
      await discB?.dispose();
      await serverA.stop();
      await serverB.stop();
    }
  });
}
