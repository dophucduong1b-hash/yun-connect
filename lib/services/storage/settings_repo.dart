import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants.dart';
import '../../core/logger.dart';

/// Dữ liệu cài đặt đầy đủ của YunConnect (tên thiết bị, cổng, thư mục lưu, tự động nhận, hiển thị mạng, giao diện, Quick Share, Web Drop).
class AppSettings {
  final String alias;
  final int port;
  final String? saveDirectory;
  final bool autoAccept;
  final bool visibleOnNetwork;

  /// `'light'` | `'dark'` | `'system'`
  final String themePreference;

  final bool quickShareEnabled;
  final bool webDropEnabled;

  const AppSettings({
    required this.alias,
    required this.port,
    this.saveDirectory,
    this.autoAccept = false,
    this.visibleOnNetwork = true,
    this.themePreference = 'system',
    this.quickShareEnabled = true,
    this.webDropEnabled = true,
  });

  AppSettings copyWith({
    String? alias,
    int? port,
    String? saveDirectory,
    bool clearSaveDirectory = false,
    bool? autoAccept,
    bool? visibleOnNetwork,
    String? themePreference,
    bool? quickShareEnabled,
    bool? webDropEnabled,
  }) {
    return AppSettings(
      alias: alias ?? this.alias,
      port: port ?? this.port,
      saveDirectory:
          clearSaveDirectory ? null : (saveDirectory ?? this.saveDirectory),
      autoAccept: autoAccept ?? this.autoAccept,
      visibleOnNetwork: visibleOnNetwork ?? this.visibleOnNetwork,
      themePreference: themePreference ?? this.themePreference,
      quickShareEnabled: quickShareEnabled ?? this.quickShareEnabled,
      webDropEnabled: webDropEnabled ?? this.webDropEnabled,
    );
  }
}

/// Quản lý đọc/ghi cài đặt vào SharedPreferences.
class SettingsRepo {
  static const String _keyAlias = 'settings_alias';
  static const String _keyPort = 'settings_port';
  static const String _keySaveDir = 'settings_save_dir';
  static const String _keyAutoAccept = 'settings_auto_accept';
  static const String _keyVisible = 'settings_visible_on_network';
  static const String _keyTheme = 'settings_theme';
  static const String _keyQuickShare = 'settings_quick_share';
  static const String _keyWebDrop = 'settings_web_drop';

  final SharedPreferences _prefs;

  SettingsRepo(this._prefs);

  /// Khởi tạo repo và tạo alias mặc định nếu người dùng chạy lần đầu.
  static Future<SettingsRepo> create() async {
    final prefs = await SharedPreferences.getInstance();
    return SettingsRepo(prefs);
  }

  Future<AppSettings> load() async {
    var alias = _prefs.getString(_keyAlias);
    if (alias == null || alias.trim().isEmpty) {
      alias = await _detectDefaultAlias();
      await _prefs.setString(_keyAlias, alias);
    }

    final savedPort = _prefs.getInt(_keyPort);
    final port = (savedPort != null && savedPort >= 1 && savedPort <= 65535)
        ? savedPort
        : AppConstants.defaultPort;

    final saveDirRaw = _prefs.getString(_keySaveDir);
    final saveDir =
        (saveDirRaw != null && saveDirRaw.trim().isNotEmpty) ? saveDirRaw : null;
    final autoAccept = _prefs.getBool(_keyAutoAccept) ?? false;
    final visible = _prefs.getBool(_keyVisible) ?? true;
    final themeRaw = _prefs.getString(_keyTheme);
    final themePref =
        (themeRaw == 'dark' || themeRaw == 'system' || themeRaw == 'light')
            ? themeRaw!
            : 'system';
    final quickShareEnabled = _prefs.getBool(_keyQuickShare) ?? true;
    final webDropEnabled = _prefs.getBool(_keyWebDrop) ?? true;

    return AppSettings(
      alias: alias,
      port: port,
      saveDirectory: saveDir,
      autoAccept: autoAccept,
      visibleOnNetwork: visible,
      themePreference: themePref,
      quickShareEnabled: quickShareEnabled,
      webDropEnabled: webDropEnabled,
    );
  }

  Future<void> saveAlias(String alias) async {
    final trimmed = alias.trim();
    if (trimmed.isEmpty || trimmed.length > 64) {
      throw ArgumentError('Alias phải dài 1..64 ký tự.');
    }
    await _prefs.setString(_keyAlias, trimmed);
  }

  Future<void> savePort(int port) async {
    if (port < 1 || port > 65535) {
      throw ArgumentError('Port phải nằm trong khoảng 1..65535.');
    }
    await _prefs.setInt(_keyPort, port);
  }

  Future<void> saveSaveDirectory(String? path) async {
    final trimmed = path?.trim() ?? '';
    if (trimmed.isEmpty) {
      await _prefs.remove(_keySaveDir);
    } else {
      await _prefs.setString(_keySaveDir, trimmed);
    }
  }

  Future<void> saveAutoAccept(bool value) async {
    await _prefs.setBool(_keyAutoAccept, value);
  }

  Future<void> saveVisibleOnNetwork(bool value) async {
    await _prefs.setBool(_keyVisible, value);
  }

  Future<void> saveThemePreference(String pref) async {
    if (pref != 'light' && pref != 'dark' && pref != 'system') return;
    await _prefs.setString(_keyTheme, pref);
  }

  Future<void> saveQuickShareEnabled(bool value) async {
    await _prefs.setBool(_keyQuickShare, value);
  }

  Future<void> saveWebDropEnabled(bool value) async {
    await _prefs.setBool(_keyWebDrop, value);
  }

  Future<String> _detectDefaultAlias() async {
    try {
      final plugin = DeviceInfoPlugin();
      String? raw;
      if (Platform.isMacOS) {
        final info = await plugin.macOsInfo;
        raw = info.computerName;
      } else if (Platform.isWindows) {
        final info = await plugin.windowsInfo;
        raw = info.computerName;
      } else if (Platform.isAndroid) {
        final info = await plugin.androidInfo;
        raw = info.model;
      }
      if (raw != null && raw.trim().isNotEmpty) {
        final cleaned = raw.trim();
        return cleaned.length > 64 ? cleaned.substring(0, 64) : cleaned;
      }
    } catch (e) {
      logDebug('Không đọc được tên thiết bị mặc định: $e');
    }

    final suffix = Random().nextInt(9000) + 1000;
    return '${AppConstants.appName}-$suffix';
  }
}
