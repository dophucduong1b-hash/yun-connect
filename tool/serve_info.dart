import 'dart:async';
import 'dart:io';

import 'package:yun_connect/core/constants.dart';
import 'package:yun_connect/core/logger.dart';
import 'package:yun_connect/models/device_info.dart';
import 'package:yun_connect/models/device_type.dart';
import 'package:yun_connect/services/client/api_client.dart';
import 'package:yun_connect/services/crypto/cert_service.dart';
import 'package:yun_connect/services/discovery/multicast_discovery.dart';
import 'package:yun_connect/services/discovery/network_info.dart';
import 'package:yun_connect/services/server/https_server.dart';
import 'package:yun_connect/services/storage/key_value_store.dart';

/// Công cụ CLI thuần Dart để chạy thử HTTPS server + Multicast discovery trên terminal
/// mà không cần build app GUI (ví dụ khi chưa cài Xcode/Android Studio).
///
/// Cách dùng: `dart run tool/serve_info.dart [port] [alias]`
Future<void> main(List<String> args) async {
  AppLogger.enabled = true;

  final port = args.isNotEmpty
      ? int.tryParse(args[0]) ?? AppConstants.defaultPort
      : AppConstants.defaultPort;
  final alias = args.length > 1 ? args[1] : 'YunConnect-CLI-$port';

  const certService = CertService();
  final identity = await certService.loadOrCreate(InMemoryKeyValueStore());
  final localIps = await const NetworkInfoService().localIPv4s();

  late final int boundPort;
  DeviceInfo buildSelfInfo() => DeviceInfo(
        alias: alias,
        deviceType: DeviceType.desktop,
        fingerprint: identity.fingerprint,
        port: boundPort,
        protocolVersion: AppConstants.protocolVersion,
      );

  final server = LanHttpsServer();
  boundPort = await server.start(identity, port, buildSelfInfo);

  final apiClient = LanApiClient();
  final discovery = MulticastDiscovery(
    selfInfoProvider: buildSelfInfo,
    apiClient: apiClient,
  );

  final sub = discovery.devices.listen((device) {
    stdout.writeln(
      '[FOUND] ${device.alias} (${device.ip}:${device.port}) '
      'code=${device.shortCode} fp=${device.fingerprint.substring(0, 12)}...',
    );
  });

  await discovery.start();

  stdout.writeln('=== YunConnect CLI (Giai đoạn 1) ===');
  stdout.writeln('Alias      : $alias');
  stdout.writeln('Algorithm  : ${identity.algorithm}');
  stdout.writeln('HTTPS Port : $boundPort');
  stdout.writeln('Short Code : ${identity.shortCode}');
  stdout.writeln('Fingerprint: ${identity.fingerprint}');
  stdout.writeln(
    'Local IPs  : ${localIps.isEmpty ? "(none - dùng 127.0.0.1 để test cục bộ)" : localIps.join(", ")}',
  );
  stdout.writeln('Nhấn Ctrl+C để dừng...');

  final completer = Completer<void>();
  StreamSubscription<ProcessSignal>? sigIntSub;
  StreamSubscription<ProcessSignal>? sigTermSub;

  Future<void> shutdown() async {
    if (completer.isCompleted) return;
    stdout.writeln('\nĐang tắt server và socket multicast...');
    await sub.cancel();
    await discovery.dispose();
    await server.stop();
    await sigIntSub?.cancel();
    await sigTermSub?.cancel();
    completer.complete();
  }

  sigIntSub = ProcessSignal.sigint.watch().listen((_) => unawaited(shutdown()));
  if (!Platform.isWindows) {
    sigTermSub =
        ProcessSignal.sigterm.watch().listen((_) => unawaited(shutdown()));
  }

  await completer.future;
}
