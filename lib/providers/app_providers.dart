import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';
import '../core/logger.dart';
import '../models/device_info.dart';
import '../models/device_type.dart';
import '../services/client/api_client.dart';
import '../services/crypto/cert_service.dart';
import '../services/discovery/android_multicast_lock.dart';
import '../services/discovery/multicast_discovery.dart';
import '../services/discovery/network_info.dart';
import '../services/discovery/subnet_scanner.dart';
import '../services/rust/rust_core_bridge.dart';
import '../services/server/https_server.dart';
import '../services/storage/secure_key_value_store.dart';
import '../services/storage/settings_repo.dart';
import 'transfer_providers.dart';

/// Xác định loại thiết bị hiện tại để hiển thị và gửi trong /info.
DeviceType currentDeviceType() {
  if (Platform.isAndroid || Platform.isIOS) return DeviceType.mobile;
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    return DeviceType.desktop;
  }
  return DeviceType.unknown;
}

final settingsRepoProvider = FutureProvider<SettingsRepo>((ref) {
  return SettingsRepo.create();
});

final settingsProvider =
    AsyncNotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async {
    final repo = await ref.watch(settingsRepoProvider.future);
    return repo.load();
  }

  Future<void> updateAlias(String newAlias) async {
    final trimmed = newAlias.trim();
    if (trimmed.isEmpty || trimmed.length > 64) return;
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData(current.copyWith(alias: trimmed));
    }
    try {
      final repo = await ref.read(settingsRepoProvider.future);
      await repo.saveAlias(trimmed);
      if (current == null) {
        state = AsyncData(await repo.load());
      }
    } catch (e) {
      logDebug('Không lưu được alias mới vào SharedPreferences: $e');
    }
    // Phát lại multicast 3 lần để các thiết bị khác cập nhật tên mới ngay.
    RustCoreBridge.instance.updateInfo(
      alias: trimmed,
      autoAccept: state.valueOrNull?.autoAccept ?? false,
    );
    final discovery = ref.read(discoveryProvider.notifier);
    discovery.announce();
    Timer(const Duration(milliseconds: 500), discovery.announce);
    Timer(const Duration(milliseconds: 1500), discovery.announce);
  }

  Future<void> updateSaveDirectory(String? path) async {
    final trimmed = path?.trim();
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData(
        current.copyWith(
          saveDirectory: trimmed,
          clearSaveDirectory: trimmed == null || trimmed.isEmpty,
        ),
      );
    }
    final repo = await ref.read(settingsRepoProvider.future);
    await repo.saveSaveDirectory(trimmed);
  }

  Future<void> setAutoAccept(bool value) async {
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData(current.copyWith(autoAccept: value));
    }
    RustCoreBridge.instance.updateInfo(
      alias: current?.alias ?? AppConstants.appName,
      autoAccept: value,
    );
    final repo = await ref.read(settingsRepoProvider.future);
    await repo.saveAutoAccept(value);
  }

  Future<void> setVisibleOnNetwork(bool value) async {
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData(current.copyWith(visibleOnNetwork: value));
    }
    final repo = await ref.read(settingsRepoProvider.future);
    await repo.saveVisibleOnNetwork(value);
    await ref.read(serverProvider.notifier).toggle(value);
    if (value) {
      ref.read(discoveryProvider.notifier).announce();
    }
  }

  Future<void> setThemePreference(String pref) async {
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData(current.copyWith(themePreference: pref));
    }
    final repo = await ref.read(settingsRepoProvider.future);
    await repo.saveThemePreference(pref);
  }

  Future<void> setQuickShareEnabled(bool value) async {
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData(current.copyWith(quickShareEnabled: value));
    }
    final repo = await ref.read(settingsRepoProvider.future);
    await repo.saveQuickShareEnabled(value);
    await ref.read(serverProvider.notifier).syncServices();
  }

  Future<void> setWebDropEnabled(bool value) async {
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData(current.copyWith(webDropEnabled: value));
    }
    final repo = await ref.read(settingsRepoProvider.future);
    await repo.saveWebDropEnabled(value);
    await ref.read(serverProvider.notifier).syncServices();
  }
}

final identityProvider = FutureProvider<DeviceIdentity>((ref) {
  const certService = CertService();
  return certService.loadOrCreate(const SecureKeyValueStore());
});

final localIpsProvider = FutureProvider<List<String>>((ref) {
  return const NetworkInfoService().localIPv4s();
});

enum ServerStatus { stopped, starting, running, error }

class ServerState {
  final ServerStatus status;
  final int port;
  final bool usingRustCore;
  final bool quickShareActive;
  final int? webDropPort;
  final String? errorMessage;

  const ServerState({
    required this.status,
    required this.port,
    this.usingRustCore = false,
    this.quickShareActive = false,
    this.webDropPort,
    this.errorMessage,
  });

  ServerState copyWith({
    ServerStatus? status,
    int? port,
    bool? usingRustCore,
    bool? quickShareActive,
    int? webDropPort,
    bool clearWebDropPort = false,
    String? errorMessage,
  }) {
    return ServerState(
      status: status ?? this.status,
      port: port ?? this.port,
      usingRustCore: usingRustCore ?? this.usingRustCore,
      quickShareActive: quickShareActive ?? this.quickShareActive,
      webDropPort: clearWebDropPort ? null : (webDropPort ?? this.webDropPort),
      errorMessage: errorMessage,
    );
  }
}

final serverProvider =
    NotifierProvider<ServerNotifier, ServerState>(ServerNotifier.new);

class ServerNotifier extends Notifier<ServerState> {
  final LanHttpsServer _server = LanHttpsServer();
  bool _rustHttpsRunning = false;
  bool _userStopped = false;
  bool _starting = false;

  @override
  ServerState build() {
    final identity = ref.watch(identityProvider).valueOrNull;
    final port = ref.watch(
      settingsProvider.select((s) => s.valueOrNull?.port),
    );
    final visible = ref.watch(
      settingsProvider.select((s) => s.valueOrNull?.visibleOnNetwork ?? true),
    );

    ref.onDispose(() {
      unawaited(_server.stop());
      RustCoreBridge.instance.stopHttpsServer();
      RustCoreBridge.instance.stopQuickShare();
      RustCoreBridge.instance.stopWebDrop();
    });

    if (identity != null &&
        port != null &&
        visible &&
        !_userStopped &&
        !_server.isRunning &&
        !_rustHttpsRunning) {
      Future.microtask(() => start());
    }

    return ServerState(
      status: (_server.isRunning || _rustHttpsRunning)
          ? ServerStatus.running
          : ServerStatus.stopped,
      port: _server.port ?? port ?? AppConstants.defaultPort,
      usingRustCore: RustCoreBridge.instance.isAvailable,
    );
  }

  DeviceInfo _buildSelfInfo(DeviceIdentity identity, int port) {
    final alias =
        ref.read(settingsProvider).valueOrNull?.alias ?? AppConstants.appName;
    return DeviceInfo(
      alias: alias,
      deviceType: currentDeviceType(),
      fingerprint: identity.fingerprint,
      port: port,
      protocolVersion: AppConstants.protocolVersion,
    );
  }

  Future<String> _rustTempRoot() async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}yunconnect_rust_incoming');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir.path;
  }

  Future<void> start() async {
    if (_starting || _server.isRunning || _rustHttpsRunning) return;
    final identity = ref.read(identityProvider).valueOrNull;
    final settings = ref.read(settingsProvider).valueOrNull;
    if (identity == null || settings == null) return;

    _starting = true;
    state = ServerState(
      status: ServerStatus.starting,
      port: settings.port,
      usingRustCore: RustCoreBridge.instance.isAvailable,
    );

    try {
      final tempRoot = await _rustTempRoot();
      var boundPort = -1;
      var usingRust = false;

      if (RustCoreBridge.instance.isAvailable) {
        boundPort = RustCoreBridge.instance.startHttpsServer(
          certPem: identity.certPem,
          keyPem: identity.keyPem,
          alias: settings.alias,
          deviceType: currentDeviceType().toJson(),
          fingerprint: identity.fingerprint,
          port: settings.port,
          protocolVersion: AppConstants.protocolVersion,
          autoAccept: settings.autoAccept,
          tempRoot: tempRoot,
        );
        if (boundPort > 0) {
          _rustHttpsRunning = true;
          usingRust = true;
        } else {
          logDebug('Rust HTTPS server trả mã $boundPort — fallback về Dart HTTPS.');
        }
      }

      if (!usingRust) {
        final receiver = ref.read(transferReceiverProvider);
        boundPort = await _server.start(
          identity,
          settings.port,
          () => _buildSelfInfo(identity, settings.port),
          configureExtraRoutes: receiver.registerRoutes,
        );
      }

      var qsActive = false;
      int? webPort;
      if (RustCoreBridge.instance.isAvailable) {
        if (settings.quickShareEnabled) {
          final qsPort = RustCoreBridge.instance.startQuickShare(
            alias: settings.alias,
            deviceType: currentDeviceType(),
            tempRoot: tempRoot,
            autoAccept: settings.autoAccept,
          );
          qsActive = qsPort > 0;
        }
        if (settings.webDropEnabled) {
          final wd = RustCoreBridge.instance.startWebDrop(
            port: AppConstants.webDropDefaultPort,
            alias: settings.alias,
            tempRoot: tempRoot,
            autoAccept: settings.autoAccept,
          );
          if (wd > 0) webPort = wd;
        }
      }

      state = ServerState(
        status: ServerStatus.running,
        port: boundPort,
        usingRustCore: RustCoreBridge.instance.isAvailable,
        quickShareActive: qsActive,
        webDropPort: webPort,
      );
    } catch (e) {
      logDebug('Không thể bật server tại cổng ${settings.port}: $e');
      state = ServerState(
        status: ServerStatus.error,
        port: settings.port,
        usingRustCore: RustCoreBridge.instance.isAvailable,
        errorMessage: e.toString(),
      );
    } finally {
      _starting = false;
    }
  }

  /// Đồng bộ lại trạng thái Quick Share & Web Drop khi người dùng bật/tắt trong Cài đặt.
  Future<void> syncServices() async {
    final settings = ref.read(settingsProvider).valueOrNull;
    if (settings == null || state.status != ServerStatus.running) return;
    if (!RustCoreBridge.instance.isAvailable) return;
    final tempRoot = await _rustTempRoot();

    var qsActive = false;
    if (settings.quickShareEnabled) {
      final qsPort = RustCoreBridge.instance.startQuickShare(
        alias: settings.alias,
        deviceType: currentDeviceType(),
        tempRoot: tempRoot,
        autoAccept: settings.autoAccept,
      );
      qsActive = qsPort > 0;
    } else {
      RustCoreBridge.instance.stopQuickShare();
    }

    int? webPort;
    if (settings.webDropEnabled) {
      final wd = RustCoreBridge.instance.startWebDrop(
        port: AppConstants.webDropDefaultPort,
        alias: settings.alias,
        tempRoot: tempRoot,
        autoAccept: settings.autoAccept,
      );
      if (wd > 0) webPort = wd;
    } else {
      RustCoreBridge.instance.stopWebDrop();
    }

    state = state.copyWith(
      quickShareActive: qsActive,
      webDropPort: webPort,
      clearWebDropPort: webPort == null,
    );
  }

  Future<void> stop() async {
    _rustHttpsRunning = false;
    RustCoreBridge.instance.stopHttpsServer();
    RustCoreBridge.instance.stopQuickShare();
    RustCoreBridge.instance.stopWebDrop();
    await _server.stop();
    final port =
        ref.read(settingsProvider).valueOrNull?.port ?? AppConstants.defaultPort;
    state = ServerState(
      status: ServerStatus.stopped,
      port: port,
      usingRustCore: RustCoreBridge.instance.isAvailable,
      quickShareActive: false,
      webDropPort: null,
    );
  }

  Future<void> toggle(bool enabled) async {
    if (enabled) {
      _userStopped = false;
      await start();
    } else {
      _userStopped = true;
      await stop();
    }
  }
}

enum DiscoverySource { multicast, scan, manual }

class DiscoveredDevice {
  final DeviceInfo info;
  final DiscoverySource source;
  final DateTime lastSeen;

  const DiscoveredDevice({
    required this.info,
    required this.source,
    required this.lastSeen,
  });
}

class DiscoveryState {
  final Map<String, DiscoveredDevice> devices;
  final bool isScanning;

  const DiscoveryState({
    this.devices = const {},
    this.isScanning = false,
  });

  List<DiscoveredDevice> get sortedDevices {
    final list = devices.values.toList();
    list.sort((a, b) => a.info.alias.compareTo(b.info.alias));
    return list;
  }

  DiscoveryState copyWith({
    Map<String, DiscoveredDevice>? devices,
    bool? isScanning,
  }) {
    return DiscoveryState(
      devices: devices ?? this.devices,
      isScanning: isScanning ?? this.isScanning,
    );
  }
}

final discoveryProvider =
    NotifierProvider<DiscoveryNotifier, DiscoveryState>(DiscoveryNotifier.new);

class DiscoveryNotifier extends Notifier<DiscoveryState> {
  MulticastDiscovery? _multicast;
  StreamSubscription<DeviceInfo>? _multicastSub;
  StreamSubscription<DeviceInfo>? _scanSub;
  LanApiClient? _apiClient;

  @override
  DiscoveryState build() {
    final identity = ref.watch(identityProvider).valueOrNull;
    final port = ref.watch(
      settingsProvider.select((s) => s.valueOrNull?.port),
    );

    ref.onDispose(_cleanup);

    if (identity != null && port != null) {
      Future.microtask(() => _initDiscovery(identity, port));
    }

    return const DiscoveryState();
  }

  DeviceInfo _buildSelfInfo(DeviceIdentity identity, int port) {
    final alias =
        ref.read(settingsProvider).valueOrNull?.alias ?? AppConstants.appName;
    return DeviceInfo(
      alias: alias,
      deviceType: currentDeviceType(),
      fingerprint: identity.fingerprint,
      port: port,
      protocolVersion: AppConstants.protocolVersion,
    );
  }

  Future<void> _initDiscovery(DeviceIdentity identity, int port) async {
    await _cleanup();

    final apiClient = LanApiClient();
    _apiClient = apiClient;

    await AndroidMulticastLock.acquire();

    final multicast = MulticastDiscovery(
      selfInfoProvider: () => _buildSelfInfo(identity, port),
      apiClient: apiClient,
    );
    _multicast = multicast;
    _multicastSub = multicast.devices.listen((info) {
      _upsertDevice(info, DiscoverySource.multicast);
    });

    try {
      await multicast.start();
    } catch (e) {
      logDebug('Không khởi động được MulticastDiscovery: $e');
    }
  }

  void _upsertDevice(DeviceInfo info, DiscoverySource source) {
    final next = Map<String, DiscoveredDevice>.from(state.devices);
    next[info.fingerprint] = DiscoveredDevice(
      info: info,
      source: source,
      lastSeen: DateTime.now(),
    );
    state = state.copyWith(devices: next);
  }

  void announce() {
    _multicast?.announce();
  }

  /// Xóa danh sách hiện tại, phát lại multicast và quét toàn bộ subnet /24.
  Future<void> refresh() async {
    final identity = ref.read(identityProvider).valueOrNull;
    final settings = ref.read(settingsProvider).valueOrNull;
    if (identity == null || settings == null) return;

    await _scanSub?.cancel();
    _scanSub = null;

    state = const DiscoveryState(devices: {}, isScanning: true);
    ref.invalidate(localIpsProvider);

    _multicast?.announce();

    final apiClient = _apiClient ?? LanApiClient();
    _apiClient = apiClient;

    final scanner = SubnetScanner(
      apiClient: apiClient,
      networkInfo: const NetworkInfoService(),
    );

    _scanSub = scanner
        .scan(
          targetPort: settings.port,
          selfFingerprint: identity.fingerprint,
        )
        .listen(
      (info) => _upsertDevice(info, DiscoverySource.scan),
      onDone: () {
        state = state.copyWith(isScanning: false);
      },
      onError: (_) {
        state = state.copyWith(isScanning: false);
      },
    );
  }

  /// Thêm thiết bị thủ công theo định dạng `ip` hoặc `ip:port`.
  Future<DeviceInfo> addManual(String rawInput) async {
    final identity = ref.read(identityProvider).valueOrNull;
    final settings = ref.read(settingsProvider).valueOrNull;
    if (identity == null || settings == null) {
      throw StateError('Ứng dụng chưa khởi tạo xong.');
    }

    final parsed = parseIpAndPort(rawInput, defaultPort: settings.port);
    final apiClient = _apiClient ?? LanApiClient();
    _apiClient = apiClient;

    final info = await apiClient.fetchInfo(
      parsed.ip,
      parsed.port,
      timeout: const Duration(seconds: 5),
    );
    if (info.fingerprint == identity.fingerprint) {
      throw const FormatException('Đây là địa chỉ của chính thiết bị này.');
    }

    _upsertDevice(info, DiscoverySource.manual);
    return info;
  }

  /// Phân tích chuỗi `ip`, `ip:port` hoặc `https://ip:port` thành cặp IP hợp lệ và cổng 1..65535.
  static ({String ip, int port}) parseIpAndPort(
    String rawInput, {
    int defaultPort = AppConstants.defaultPort,
  }) {
    var trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Địa chỉ IP trống.');
    }
    trimmed = trimmed
        .replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')
        .split('/')
        .first
        .trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Địa chỉ IP trống.');
    }

    String ipPart = trimmed;
    int port = defaultPort;

    if (trimmed.contains(':')) {
      final idx = trimmed.lastIndexOf(':');
      ipPart = trimmed.substring(0, idx).trim();
      final portStr = trimmed.substring(idx + 1).trim();
      final parsedPort = int.tryParse(portStr);
      if (parsedPort == null || parsedPort < 1 || parsedPort > 65535) {
        throw const FormatException('Cổng không hợp lệ.');
      }
      port = parsedPort;
    }

    final addr = InternetAddress.tryParse(ipPart);
    if (addr == null || addr.type != InternetAddressType.IPv4) {
      throw const FormatException('Địa chỉ IPv4 không hợp lệ.');
    }

    return (ip: addr.address, port: port);
  }

  Future<void> _cleanup() async {
    await _scanSub?.cancel();
    _scanSub = null;
    await _multicastSub?.cancel();
    _multicastSub = null;
    await _multicast?.dispose();
    _multicast = null;
    await AndroidMulticastLock.release();
  }
}
