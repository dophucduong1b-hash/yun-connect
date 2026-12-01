import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/constants.dart';
import '../../core/logger.dart';
import '../../models/device_info.dart';
import '../../models/protocol/multicast_message.dart';
import '../client/api_client.dart';

/// Dịch vụ tìm kiếm thiết bị tự động trong LAN bằng UDP multicast.
class MulticastDiscovery {
  final DeviceInfo Function() selfInfoProvider;
  final LanApiClient apiClient;
  final int multicastPort;
  final String multicastGroup;

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _socketSub;
  final List<Timer> _announceTimers = <Timer>[];
  final StreamController<DeviceInfo> _devicesController =
      StreamController<DeviceInfo>.broadcast();

  bool _disposed = false;

  MulticastDiscovery({
    required this.selfInfoProvider,
    required this.apiClient,
    this.multicastPort = AppConstants.multicastPort,
    this.multicastGroup = AppConstants.multicastGroup,
  });

  Stream<DeviceInfo> get devices => _devicesController.stream;
  bool get isRunning => _socket != null;

  /// Bắt đầu lắng nghe multicast và phát gói announce ở mốc 0s, 1s, 3s.
  Future<void> start() async {
    if (_disposed) {
      throw StateError('MulticastDiscovery đã bị hủy.');
    }
    await stop();

    final socket = await _bindSocket();
    socket.multicastLoopback = true;
    await _joinMulticastInterfaces(socket);

    _socket = socket;
    _socketSub = socket.listen(
      (RawSocketEvent event) {
        if (event == RawSocketEvent.read) {
          _handleIncomingDatagrams();
        }
      },
      onError: (Object error) {
        logDebug('Lỗi socket multicast: $error');
      },
    );

    // Phát announce 3 lần để giảm rớt gói UDP khi mới vào mạng.
    announce();
    _announceTimers.add(Timer(const Duration(seconds: 1), announce));
    _announceTimers.add(Timer(const Duration(seconds: 3), announce));
  }

  Future<RawDatagramSocket> _bindSocket() async {
    final useReusePort = Platform.isMacOS || Platform.isLinux;
    if (useReusePort) {
      try {
        return await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          multicastPort,
          reuseAddress: true,
          reusePort: true,
        );
      } catch (e) {
        logDebug('Bind multicast với reusePort thất bại, thử lại không có reusePort: $e');
      }
    }
    return RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      multicastPort,
      reuseAddress: true,
    );
  }

  Future<void> _joinMulticastInterfaces(RawDatagramSocket socket) async {
    final groupAddr = InternetAddress(multicastGroup);
    bool joinedAny = false;

    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        try {
          socket.joinMulticast(groupAddr, iface);
          joinedAny = true;
        } catch (e) {
          logDebug('Không join multicast trên interface ${iface.name}: $e');
        }
      }
    } catch (e) {
      logDebug('Không liệt kê được NetworkInterface cho multicast: $e');
    }

    if (!joinedAny) {
      try {
        socket.joinMulticast(groupAddr);
      } catch (e) {
        logDebug('Không join multicast mặc định: $e');
      }
    }
  }

  /// Phát gói UDP multicast thông báo sự hiện diện của thiết bị này.
  void announce() {
    _sendMulticast(MulticastMessageType.announce);
  }

  void _sendReply() {
    _sendMulticast(MulticastMessageType.reply);
  }

  void _sendMulticast(MulticastMessageType type) {
    final socket = _socket;
    if (socket == null) return;

    final self = selfInfoProvider();
    final msg = MulticastMessage.fromDeviceInfo(self, type: type);
    final payload = utf8.encode(jsonEncode(msg.toJson()));

    try {
      socket.send(payload, InternetAddress(multicastGroup), multicastPort);
    } catch (e) {
      logDebug('Không gửi được gói multicast ${type.name}: $e');
    }
  }

  void _handleIncomingDatagrams() {
    final socket = _socket;
    if (socket == null) return;

    while (true) {
      final datagram = socket.receive();
      if (datagram == null) break;
      unawaited(_processDatagram(datagram));
    }
  }

  Future<void> _processDatagram(Datagram datagram) async {
    try {
      final decoded = jsonDecode(utf8.decode(datagram.data));
      if (decoded is! Map<String, dynamic>) return;

      final msg = MulticastMessage.fromJson(decoded);
      final self = selfInfoProvider();

      // Bỏ qua gói tin do chính thiết bị này phát ra (kể cả khi bật multicastLoopback).
      if (msg.fingerprint == self.fingerprint) return;

      final senderIp = datagram.address.address;

      // Xác minh qua HTTPS /info để đảm bảo thiết bị thực sự sở hữu chứng chỉ khớp fingerprint.
      final info = await apiClient.fetchInfo(
        senderIp,
        msg.port,
        expectedFingerprint: msg.fingerprint,
      );

      if (!_devicesController.isClosed) {
        _devicesController.add(info);
      }

      // Chỉ trả lời các gói announce, tuyệt đối không trả lời reply để tránh vòng lặp.
      if (msg.type == MulticastMessageType.announce) {
        _sendReply();
      }
    } catch (e) {
      // Bỏ qua gói lạ hoặc thiết bị không xác minh được qua HTTPS.
      logDebug('Bỏ qua gói multicast không hợp lệ hoặc không xác minh được: $e');
    }
  }

  /// Dừng lắng nghe và hủy các lịch phát announce.
  Future<void> stop() async {
    for (final timer in _announceTimers) {
      timer.cancel();
    }
    _announceTimers.clear();

    final sub = _socketSub;
    _socketSub = null;
    await sub?.cancel();

    final socket = _socket;
    _socket = null;
    socket?.close();
  }

  Future<void> dispose() async {
    _disposed = true;
    await stop();
    await _devicesController.close();
  }
}
