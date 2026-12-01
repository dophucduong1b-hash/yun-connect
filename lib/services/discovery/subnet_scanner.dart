import 'dart:async';

import '../../core/logger.dart';
import '../../models/device_info.dart';
import '../client/api_client.dart';
import 'network_info.dart';

/// Quét dự phòng dải /24 bằng HTTPS GET /api/v1/info khi router chặn UDP multicast.
class SubnetScanner {
  final LanApiClient apiClient;
  final NetworkInfoService networkInfo;

  const SubnetScanner({
    required this.apiClient,
    required this.networkInfo,
  });

  /// Quét tất cả subnet /24 cục bộ; có thể hủy giữa chừng bằng cách cancel Subscription.
  Stream<DeviceInfo> scan({
    required int targetPort,
    required String selfFingerprint,
    int concurrency = 50,
    Duration timeout = const Duration(milliseconds: 1500),
  }) {
    late final StreamController<DeviceInfo> controller;
    bool cancelled = false;

    controller = StreamController<DeviceInfo>(
      onListen: () async {
        try {
          final localIps = await networkInfo.localIPv4s();
          if (cancelled || localIps.isEmpty) {
            await controller.close();
            return;
          }

          final candidates = _buildCandidates(localIps);
          int nextIndex = 0;

          Future<void> worker() async {
            while (!cancelled) {
              if (nextIndex >= candidates.length) return;
              final ip = candidates[nextIndex++];
              try {
                final info = await apiClient.fetchInfo(
                  ip,
                  targetPort,
                  timeout: timeout,
                );
                if (!cancelled &&
                    info.fingerprint != selfFingerprint &&
                    !controller.isClosed) {
                  controller.add(info);
                }
              } catch (_) {
                // Phần lớn IP trong subnet không mở cổng YunConnect; bỏ qua nhanh.
              }
            }
          }

          final workerCount = concurrency.clamp(1, candidates.length);
          await Future.wait(List.generate(workerCount, (_) => worker()));
        } catch (e) {
          logDebug('Lỗi khi quét subnet: $e');
        } finally {
          if (!controller.isClosed) {
            await controller.close();
          }
        }
      },
      onCancel: () {
        cancelled = true;
      },
    );

    return controller.stream;
  }

  List<String> _buildCandidates(List<String> localIps) {
    final localSet = localIps.toSet();
    final seenSubnets = <String>{};
    final result = <String>[];

    for (final ip in localIps) {
      final parts = ip.split('.');
      if (parts.length != 4) continue;
      final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
      if (!seenSubnets.add(prefix)) continue;

      for (int host = 1; host <= 254; host++) {
        final candidate = '$prefix.$host';
        if (!localSet.contains(candidate)) {
          result.add(candidate);
        }
      }
    }
    return result;
  }
}
