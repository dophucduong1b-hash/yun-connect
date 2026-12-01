import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../../core/logger.dart';
import '../../models/device_info.dart';
import '../../models/device_type.dart';
import '../../models/transfer/transfer_models.dart';

// =========================================================================
// C-ABI Typedefs khớp chính xác với rust/yunconnect_core/src/lib.rs
// =========================================================================

typedef _VersionNative = Pointer<Utf8> Function();
typedef _VersionDart = Pointer<Utf8> Function();

typedef _FreeStringNative = Void Function(Pointer<Utf8>);
typedef _FreeStringDart = void Function(Pointer<Utf8>);

typedef _PollEventsNative = Pointer<Utf8> Function();
typedef _PollEventsDart = Pointer<Utf8> Function();

typedef _RespondIncomingNative = Int32 Function(Pointer<Utf8>, Int32);
typedef _RespondIncomingDart = int Function(Pointer<Utf8>, int);

typedef _ServerStartNative = Int32 Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);
typedef _ServerStartDart = int Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
);

typedef _UpdateInfoNative = Void Function(Pointer<Utf8>, Int32);
typedef _UpdateInfoDart = void Function(Pointer<Utf8>, int);

typedef _VoidFnNative = Void Function();
typedef _VoidFnDart = void Function();

typedef _SendStartNative = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _SendStartDart = Pointer<Utf8> Function(Pointer<Utf8>);

typedef _QuickShareStartNative = Int32 Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Int32,
);
typedef _QuickShareStartDart = int Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  int,
);

typedef _WebDropStartNative = Int32 Function(
  Int32,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Int32,
);
typedef _WebDropStartDart = int Function(
  int,
  Pointer<Utf8>,
  Pointer<Utf8>,
  int,
);

/// Dữ liệu một file/text đã được Rust ghi vào thư mục tạm chờ Dart xuất ra Downloads/MediaStore.
class RustSavedTempItem {
  final String id;
  final String fileName;
  final String relativePath;
  final String mimeType;
  final int size;
  final String? tempPath;
  final String? textContent;

  const RustSavedTempItem({
    required this.id,
    required this.fileName,
    required this.relativePath,
    required this.mimeType,
    required this.size,
    this.tempPath,
    this.textContent,
  });

  factory RustSavedTempItem.fromJson(Map<String, dynamic> json) {
    return RustSavedTempItem(
      id: (json['id'] as String?) ?? '',
      fileName: (json['fileName'] as String?) ?? 'file',
      relativePath: (json['relativePath'] as String?) ?? 'file',
      mimeType: (json['mimeType'] as String?) ?? 'application/octet-stream',
      size: (json['size'] as num?)?.toInt() ?? 0,
      tempPath: json['tempPath'] as String?,
      textContent: json['textContent'] as String?,
    );
  }
}

/// Sự kiện JSON đọc từ vòng sự kiện lõi Rust.
class RustCoreEvent {
  final String type;
  final Map<String, dynamic> raw;

  const RustCoreEvent({required this.type, required this.raw});

  String get source => (raw['source'] as String?) ?? 'yunconnect';
  String? get pinCode => raw['pinCode'] as String?;
  String get requestId => (raw['requestId'] as String?) ?? '';
  String get sessionId => (raw['sessionId'] as String?) ?? '';
  String get direction => (raw['direction'] as String?) ?? 'receive';
  String get statusRaw => (raw['status'] as String?) ?? 'transferring';
}

/// Cầu nối Dart FFI tới thư viện gốc `yunconnect_core` (Android `.so`, macOS `.dylib`, Windows `.dll`).
class RustCoreBridge {
  RustCoreBridge._() {
    _tryLoad();
  }

  static final RustCoreBridge instance = RustCoreBridge._();

  bool _available = false;
  bool get isAvailable => _available;

  late final _VersionDart _version;
  late final _FreeStringDart _freeString;
  late final _PollEventsDart _pollEvents;
  late final _RespondIncomingDart _respondIncoming;
  late final _ServerStartDart _serverStart;
  late final _UpdateInfoDart _updateInfo;
  late final _VoidFnDart _serverStop;
  late final _VoidFnDart _cancelReceive;
  late final _SendStartDart _sendStart;
  late final _VoidFnDart _sendCancel;
  late final _QuickShareStartDart _quickShareStart;
  late final _VoidFnDart _quickShareStop;
  late final _WebDropStartDart _webDropStart;
  late final _VoidFnDart _webDropStop;

  final StreamController<RustCoreEvent> _eventsController =
      StreamController<RustCoreEvent>.broadcast();
  Timer? _pollTimer;

  Stream<RustCoreEvent> get events => _eventsController.stream;

  void _tryLoad() {
    // Trong unit test Dart VM không chạy app bundle, bỏ qua tải thư viện gốc trừ khi có.
    try {
      final DynamicLibrary lib;
      if (Platform.isAndroid) {
        lib = DynamicLibrary.open('libyunconnect_core.so');
      } else if (Platform.isMacOS) {
        DynamicLibrary? opened;
        final exeDir = File(Platform.resolvedExecutable).parent.path;
        final candidates = <String>[
          '$exeDir/../Frameworks/libyunconnect_core.dylib',
          'libyunconnect_core.dylib',
        ];
        for (final path in candidates) {
          try {
            opened = DynamicLibrary.open(path);
            break;
          } catch (_) {}
        }
        if (opened == null) return;
        lib = opened;
      } else if (Platform.isWindows) {
        DynamicLibrary? opened;
        final exeDir = File(Platform.resolvedExecutable).parent.path;
        final candidates = <String>[
          '$exeDir\\yunconnect_core.dll',
          'yunconnect_core.dll',
        ];
        for (final path in candidates) {
          try {
            opened = DynamicLibrary.open(path);
            break;
          } catch (_) {}
        }
        if (opened == null) return;
        lib = opened;
      } else {
        return;
      }

      _version = lib.lookupFunction<_VersionNative, _VersionDart>('yunconnect_version');
      _freeString =
          lib.lookupFunction<_FreeStringNative, _FreeStringDart>('yunconnect_free_string');
      _pollEvents =
          lib.lookupFunction<_PollEventsNative, _PollEventsDart>('yunconnect_poll_events');
      _respondIncoming =
          lib.lookupFunction<_RespondIncomingNative, _RespondIncomingDart>(
        'yunconnect_respond_incoming',
      );
      _serverStart =
          lib.lookupFunction<_ServerStartNative, _ServerStartDart>('yunconnect_server_start');
      _updateInfo = lib.lookupFunction<_UpdateInfoNative, _UpdateInfoDart>(
        'yunconnect_server_update_info',
      );
      _serverStop =
          lib.lookupFunction<_VoidFnNative, _VoidFnDart>('yunconnect_server_stop');
      _cancelReceive =
          lib.lookupFunction<_VoidFnNative, _VoidFnDart>('yunconnect_cancel_receive');
      _sendStart =
          lib.lookupFunction<_SendStartNative, _SendStartDart>('yunconnect_send_start');
      _sendCancel =
          lib.lookupFunction<_VoidFnNative, _VoidFnDart>('yunconnect_send_cancel');
      _quickShareStart =
          lib.lookupFunction<_QuickShareStartNative, _QuickShareStartDart>(
        'yunconnect_quickshare_start',
      );
      _quickShareStop =
          lib.lookupFunction<_VoidFnNative, _VoidFnDart>('yunconnect_quickshare_stop');
      _webDropStart =
          lib.lookupFunction<_WebDropStartNative, _WebDropStartDart>('yunconnect_webdrop_start');
      _webDropStop =
          lib.lookupFunction<_VoidFnNative, _VoidFnDart>('yunconnect_webdrop_stop');

      _available = true;
      _ensurePolling();
    } catch (e) {
      logDebug('Rust core FFI chưa nạp (dùng Dart fallback): $e');
      _available = false;
    }
  }

  String _takeOwnedCString(Pointer<Utf8> ptr) {
    if (ptr == nullptr) return '';
    try {
      return ptr.toDartString();
    } finally {
      _freeString(ptr);
    }
  }

  String? engineVersion() {
    if (!_available) return null;
    return _takeOwnedCString(_version());
  }

  void _ensurePolling() {
    _pollTimer ??= Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => _drainOnce(),
    );
  }

  void _drainOnce() {
    if (!_available) return;
    final jsonStr = _takeOwnedCString(_pollEvents());
    if (jsonStr.isEmpty || jsonStr == '[]') return;
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final t = (item['type'] as String?) ?? '';
            _eventsController.add(RustCoreEvent(type: t, raw: item));
          }
        }
      }
    } catch (e) {
      logDebug('Lỗi phân tích sự kiện Rust core: $e');
    }
  }

  int startHttpsServer({
    required String certPem,
    required String keyPem,
    required String alias,
    required String deviceType,
    required String fingerprint,
    required int port,
    required String protocolVersion,
    required bool autoAccept,
    required String tempRoot,
  }) {
    if (!_available) return -1;
    final cfgJson = jsonEncode({
      'alias': alias,
      'deviceType': deviceType,
      'fingerprint': fingerprint,
      'port': port,
      'protocolVersion': protocolVersion,
      'autoAccept': autoAccept,
      'tempRoot': tempRoot,
    });
    final cCert = certPem.toNativeUtf8();
    final cKey = keyPem.toNativeUtf8();
    final cCfg = cfgJson.toNativeUtf8();
    try {
      return _serverStart(cCert, cKey, cCfg);
    } finally {
      calloc.free(cCert);
      calloc.free(cKey);
      calloc.free(cCfg);
    }
  }

  void updateInfo({required String alias, required bool autoAccept}) {
    if (!_available) return;
    final cAlias = alias.toNativeUtf8();
    try {
      _updateInfo(cAlias, autoAccept ? 1 : 0);
    } finally {
      calloc.free(cAlias);
    }
  }

  void stopHttpsServer() {
    if (!_available) return;
    _serverStop();
  }

  void cancelReceive() {
    if (!_available) return;
    _cancelReceive();
  }

  bool respondIncoming(String requestId, bool accepted) {
    if (!_available) return false;
    final cReq = requestId.toNativeUtf8();
    try {
      return _respondIncoming(cReq, accepted ? 1 : 0) == 1;
    } finally {
      calloc.free(cReq);
    }
  }

  String startSend({
    required DeviceInfo selfInfo,
    required DeviceInfo target,
    required List<PendingSendItem> items,
  }) {
    if (!_available) return 'ERR:UNAVAILABLE';
    final payload = jsonEncode({
      'selfInfo': {
        'alias': selfInfo.alias,
        'deviceType': selfInfo.deviceType.toJson(),
        'fingerprint': selfInfo.fingerprint,
        'port': selfInfo.port,
        'protocolVersion': selfInfo.protocolVersion,
      },
      'target': {
        'alias': target.alias,
        'deviceType': target.deviceType.toJson(),
        'fingerprint': target.fingerprint,
        'port': target.port,
        'ip': target.ip,
        'protocolVersion': target.protocolVersion,
      },
      'items': [
        for (final item in items)
          {
            'metadata': {
              'id': item.metadata.id,
              'fileName': item.metadata.fileName,
              'relativePath': item.metadata.relativePath,
              'size': item.metadata.size,
              'mimeType': item.metadata.mimeType,
              'isText': item.metadata.isText,
              'preview': item.metadata.preview,
            },
            'localPath': item.localPath,
            'textContent': item.textContent,
          },
      ],
    });
    final cPayload = payload.toNativeUtf8();
    try {
      return _takeOwnedCString(_sendStart(cPayload));
    } finally {
      calloc.free(cPayload);
    }
  }

  void cancelSend() {
    if (!_available) return;
    _sendCancel();
  }

  int startQuickShare({
    required String alias,
    required DeviceType deviceType,
    required String tempRoot,
    required bool autoAccept,
  }) {
    if (!_available) return -1;
    final cAlias = alias.toNativeUtf8();
    final cType = deviceType.toJson().toNativeUtf8();
    final cTemp = tempRoot.toNativeUtf8();
    try {
      return _quickShareStart(cAlias, cType, cTemp, autoAccept ? 1 : 0);
    } finally {
      calloc.free(cAlias);
      calloc.free(cType);
      calloc.free(cTemp);
    }
  }

  void stopQuickShare() {
    if (!_available) return;
    _quickShareStop();
  }

  int startWebDrop({
    required int port,
    required String alias,
    required String tempRoot,
    required bool autoAccept,
  }) {
    if (!_available) return -1;
    final cAlias = alias.toNativeUtf8();
    final cTemp = tempRoot.toNativeUtf8();
    try {
      return _webDropStart(port, cAlias, cTemp, autoAccept ? 1 : 0);
    } finally {
      calloc.free(cAlias);
      calloc.free(cTemp);
    }
  }

  void stopWebDrop() {
    if (!_available) return;
    _webDropStop();
  }

  /// Chuyển đổi JSON `peer` từ sự kiện Rust thành [DeviceInfo].
  static DeviceInfo parsePeer(Map<String, dynamic> map) {
    return DeviceInfo(
      alias: (map['alias'] as String?) ?? 'Device',
      deviceType: DeviceType.fromString(map['deviceType']),
      fingerprint: (map['fingerprint'] as String?) ??
          '0000000000000000000000000000000000000000000000000000000000000000',
      port: (map['port'] as num?)?.toInt() ?? 0,
      ip: map['ip'] as String?,
      protocolVersion: (map['protocolVersion'] as String?) ?? '1',
    );
  }

  static TransferItemMetadata parseItem(Map<String, dynamic> map) {
    return TransferItemMetadata(
      id: (map['id'] as String?) ?? '',
      fileName: (map['fileName'] as String?) ?? 'file',
      relativePath: (map['relativePath'] as String?) ?? 'file',
      size: (map['size'] as num?)?.toInt() ?? 0,
      mimeType: (map['mimeType'] as String?) ?? 'application/octet-stream',
      isText: map['isText'] == true,
      preview: map['preview'] as String?,
    );
  }

  static TransferStatus parseStatus(String raw) {
    switch (raw) {
      case 'waiting_approval':
        return TransferStatus.waitingApproval;
      case 'transferring':
        return TransferStatus.transferring;
      case 'completed':
        return TransferStatus.completed;
      case 'declined':
        return TransferStatus.declined;
      case 'cancelled':
        return TransferStatus.cancelled;
      default:
        return TransferStatus.failed;
    }
  }
}
