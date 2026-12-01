import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/logger.dart';
import 'key_value_store.dart';

/// Lưu trữ khóa bí mật và chứng chỉ bằng Keystore (Android) / DPAPI (Windows) / Keychain (macOS).
///
/// Trên bản macOS ký ad-hoc (không có provisioning profile Apple Developer), Data Protection
/// Keychain có thể trả lỗi `-34018` (`errSecMissingEntitlement`); lớp này tự động dùng Keychain
/// thường hoặc fallback sang tệp riêng tư bên trong thư mục App Sandbox (`chmod 600`).
class SecureKeyValueStore implements KeyValueStore {
  final FlutterSecureStorage _storage;

  const SecureKeyValueStore([
    FlutterSecureStorage? storage,
  ]) : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<String?> read(String key) async {
    if (Platform.isMacOS) {
      return _readMacFallbackFile(key);
    }
    try {
      return await _storage.read(key: key);
    } on PlatformException catch (e) {
      logDebug('SecureStorage read lỗi ($e), chuyển sang tệp riêng tư cục bộ.');
      return _readMacFallbackFile(key);
    }
  }

  @override
  Future<void> write(String key, String value) async {
    if (Platform.isMacOS) {
      await _writeMacFallbackFile(key, value);
      return;
    }
    try {
      await _storage.write(key: key, value: value);
    } on PlatformException catch (e) {
      logDebug('SecureStorage write lỗi ($e), chuyển sang tệp riêng tư cục bộ.');
      await _writeMacFallbackFile(key, value);
    }
  }

  @override
  Future<void> delete(String key) async {
    if (Platform.isMacOS) {
      await _deleteMacFallbackFile(key);
      return;
    }
    try {
      await _storage.delete(key: key);
    } on PlatformException catch (e) {
      logDebug('SecureStorage delete lỗi ($e), xóa ở tệp riêng tư cục bộ.');
      await _deleteMacFallbackFile(key);
    }
  }

  Future<File> _fallbackFile() async {
    final dir = await getApplicationSupportDirectory();
    final secureDir = Directory('${dir.path}${Platform.pathSeparator}identity');
    if (!await secureDir.exists()) {
      await secureDir.create(recursive: true);
    }
    return File('${secureDir.path}${Platform.pathSeparator}keystore.json');
  }

  Future<Map<String, String>> _loadMap() async {
    final file = await _fallbackFile();
    if (!await file.exists()) return <String, String>{};
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        return decoded.map(
          (k, v) => MapEntry(k.toString(), v.toString()),
        );
      }
    } catch (_) {}
    return <String, String>{};
  }

  Future<void> _saveMap(Map<String, String> data) async {
    final file = await _fallbackFile();
    await file.writeAsString(jsonEncode(data), flush: true);
    if (!Platform.isWindows) {
      try {
        await Process.run('chmod', ['600', file.path]);
      } catch (_) {}
    }
  }

  Future<String?> _readMacFallbackFile(String key) async {
    final map = await _loadMap();
    return map[key];
  }

  Future<void> _writeMacFallbackFile(String key, String value) async {
    final map = await _loadMap();
    map[key] = value;
    await _saveMap(map);
  }

  Future<void> _deleteMacFallbackFile(String key) async {
    final map = await _loadMap();
    map.remove(key);
    await _saveMap(map);
  }
}
