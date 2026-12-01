/// Giao diện lưu trữ key-value cho khóa bí mật và chứng chỉ.
/// Tách khỏi Flutter để có thể test và chạy CLI bằng [InMemoryKeyValueStore].
abstract class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Bản cài đặt lưu trên RAM dùng cho unit test và công cụ CLI.
class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> _storage = <String, String>{};

  @override
  Future<String?> read(String key) async => _storage[key];

  @override
  Future<void> write(String key, String value) async {
    _storage[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _storage.remove(key);
  }
}
