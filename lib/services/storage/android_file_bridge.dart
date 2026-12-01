import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants.dart';
import '../../core/logger.dart';
import '../../core/path_sanitizer.dart';
import '../../models/transfer/transfer_models.dart';

/// Kết quả đọc clipboard hệ thống (gồm cả văn bản lẫn tệp tin nếu hệ điều hành hỗ trợ).
typedef NativeClipboardData = ({
  String text,
  List<PendingSendItem> files,
  bool sandboxBlockedFiles,
});

/// Giao diện lưu và chọn file theo từng nền tảng (hỗ trợ mock/test không cần UI hệ điều hành).
abstract class FileTransferStorage {
  /// Mở trình chọn nhiều file của hệ thống.
  Future<List<PendingSendItem>> pickFiles();

  /// Mở trình chọn thư mục của hệ thống và liệt kê toàn bộ file bên trong kèm relativePath.
  Future<List<PendingSendItem>> pickFolder();

  /// Chọn một thư mục đích lưu file (trả về đường dẫn thư mục, không quét nội dung bên trong).
  Future<String?> pickSaveDirectory() async => null;

  /// Đọc clipboard hệ thống (text + file/ảnh đang copy nếu có).
  Future<NativeClipboardData> readNativeClipboard() async => (
        text: '',
        files: const <PendingSendItem>[],
        sandboxBlockedFiles: false,
      );

  /// Trên Windows, mở bảng lịch sử Clipboard gốc (`Win+V`); nền tảng khác trả `false`.
  Future<bool> triggerWindowsClipboardHistory() async => false;

  /// Mở thư mục đã lưu file trên trình quản lý tệp của hệ điều hành.
  Future<void> openSavedFolder({String? path}) async {}

  /// Thư mục tạm để ghi file `.part` khi đang nhận trước khi kiểm tra SHA-256.
  Future<Directory> createIncomingTempDir(String sessionId);

  /// Di chuyển/xuất file tạm đã xác minh SHA-256 sang thư mục đích của người dùng.
  /// Trả về đường dẫn hiển thị cho người dùng (ví dụ `Download/YunConnect/photo.jpg`).
  Future<String> saveReceivedFile({
    required File tempFile,
    required String relativePath,
    required String fileName,
    required String mimeType,
    String? saveDirectory,
  });

  /// Dọn dẹp thư mục tạm staging của phía gửi (nếu có).
  Future<void> clearStaging();
}

/// Cầu nối chọn và lưu file đa nền tảng qua MethodChannel `yun_connect/files`:
/// - Android: SAF (`ACTION_OPEN_DOCUMENT` / `ACTION_OPEN_DOCUMENT_TREE`) + `MediaStore.Downloads`
/// - macOS: `NSOpenPanel` (tương thích App Sandbox) + `~/Downloads/YunConnect`
/// - Windows: Win32 `IFileOpenDialog` + `Downloads\YunConnect`
class AndroidFileBridge implements FileTransferStorage {
  static const MethodChannel _channel = MethodChannel('yun_connect/files');
  static const Uuid _uuid = Uuid();
  static String? _lastSyncedThemePref;
  static final Set<VoidCallback> _windowFocusListeners = <VoidCallback>{};

  static void addWindowFocusListener(VoidCallback listener) {
    _windowFocusListeners.add(listener);
  }

  static void removeWindowFocusListener(VoidCallback listener) {
    _windowFocusListeners.remove(listener);
  }

  static void syncWindowTheme(String pref) {
    if (!(Platform.isMacOS || Platform.isWindows)) return;
    if (_lastSyncedThemePref == pref) return;
    _lastSyncedThemePref = pref;
    _channel.invokeMethod<void>('setWindowTheme', pref).catchError((_) {});
  }

  static Future<bool> shareViaAirDrop(List<String> paths) async {
    if (!Platform.isMacOS || paths.isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('shareViaAirDrop', paths);
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  const AndroidFileBridge();

  @override
  Future<List<PendingSendItem>> pickFiles() async {
    if (Platform.isAndroid) {
      final raw = await _channel.invokeMethod<List<Object?>>('pickFiles');
      return _parseAndroidPickedList(raw);
    }
    if (Platform.isMacOS || Platform.isWindows) {
      final raw = await _channel.invokeMethod<List<Object?>>('pickFiles');
      return _itemsFromDesktopFilePaths(raw);
    }
    throw UnsupportedError('Nền tảng hiện tại chưa hỗ trợ chọn file.');
  }

  @override
  Future<List<PendingSendItem>> pickFolder() async {
    if (Platform.isAndroid) {
      final raw = await _channel.invokeMethod<List<Object?>>('pickFolder');
      return _parseAndroidPickedList(raw);
    }
    if (Platform.isMacOS || Platform.isWindows) {
      final raw = await _channel.invokeMethod<List<Object?>>('pickFolder');
      if (raw == null || raw.isEmpty) return const [];
      final folderPath = raw.first as String?;
      if (folderPath == null || folderPath.isEmpty) return const [];
      return collectFolderItems(Directory(folderPath));
    }
    throw UnsupportedError('Nền tảng hiện tại chưa hỗ trợ chọn thư mục.');
  }

  @override
  Future<String?> pickSaveDirectory() async {
    if (Platform.isMacOS || Platform.isWindows) {
      final raw = await _channel.invokeMethod<List<Object?>>('pickFolder');
      if (raw == null || raw.isEmpty) return null;
      final folderPath = raw.first as String?;
      return (folderPath == null || folderPath.isEmpty) ? null : folderPath;
    }
    return null;
  }

  @override
  Future<NativeClipboardData> readNativeClipboard() async {
    var nativeText = '';
    var sandboxBlockedFiles = false;
    final files = <PendingSendItem>[];

    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'readClipboard',
      );
      if (raw != null) {
        nativeText = (raw['text'] as String?)?.trim() ?? '';
        sandboxBlockedFiles = raw['sandboxBlockedFiles'] == true;
        final rawDesktopFiles = raw['files'] as List<Object?>?;
        final rawAndroidFiles = raw['androidFiles'] as List<Object?>?;

        if (rawDesktopFiles != null && rawDesktopFiles.isNotEmpty) {
          files.addAll(
            await itemsFromDesktopPaths(
              rawDesktopFiles.whereType<String>().toList(growable: false),
            ),
          );
        }
        if (rawAndroidFiles != null && rawAndroidFiles.isNotEmpty) {
          files.addAll(parseAndroidItems(rawAndroidFiles));
        }
      }
    } catch (_) {
      // Bỏ qua lỗi channel khi chạy unit test hoặc khi nền tảng từ chối quyền phụ.
    }

    if (nativeText.isEmpty && files.isEmpty && !sandboxBlockedFiles) {
      try {
        final clip = await Clipboard.getData(Clipboard.kTextPlain);
        nativeText = clip?.text?.trim() ?? '';
      } catch (_) {}
    }

    return (
      text: nativeText,
      files: files,
      sandboxBlockedFiles: sandboxBlockedFiles,
    );
  }

  @override
  Future<bool> triggerWindowsClipboardHistory() async {
    if (!Platform.isWindows) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'triggerWindowsClipboardHistory',
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openSavedFolder({String? path}) async {
    var target = path?.trim();
    if ((target == null || target.isEmpty) &&
        (Platform.isMacOS || Platform.isWindows)) {
      final downloads = await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      target = '${downloads.path}${Platform.pathSeparator}YunConnect';
    }
    try {
      await _channel.invokeMethod<bool>(
        'openFolder',
        <String, Object?>{'path': ?target},
      );
    } catch (e) {
      logDebug('Không mở được thư mục lưu: $e');
    }
  }

  /// Đăng ký lắng nghe sự kiện kéo-thả file/văn bản từ hệ điều hành (macOS, Windows, Android).
  static void registerDropCallbacks({
    VoidCallback? onDragEnter,
    VoidCallback? onDragExit,
    ValueChanged<List<Object?>>? onFilesDropped,
    ValueChanged<String>? onTextDropped,
  }) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onDragEnter':
          onDragEnter?.call();
        case 'onDragExit':
          onDragExit?.call();
        case 'onFilesDropped':
          final args = call.arguments;
          if (args is List<Object?>) {
            onFilesDropped?.call(args);
          }
        case 'onTextDropped':
          final text = call.arguments;
          if (text is String && text.trim().isNotEmpty) {
            onTextDropped?.call(text.trim());
          }
        case 'onWindowFocused':
          for (final listener in List<VoidCallback>.from(_windowFocusListeners)) {
            listener();
          }
      }
    });
  }

  static void clearDropCallbacks() {
    _channel.setMethodCallHandler(null);
  }

  /// Chuyển danh sách đường dẫn drop hoặc clipboard desktop (hỗ trợ cả file lẫn thư mục đệ quy).
  static Future<List<PendingSendItem>> itemsFromDesktopPaths(
    List<String> rawPaths,
  ) async {
    final items = <PendingSendItem>[];
    for (final raw in rawPaths) {
      if (raw.isEmpty) continue;
      final dir = Directory(raw);
      if (await dir.exists()) {
        items.addAll(await collectFolderItems(dir));
        continue;
      }
      final file = File(raw);
      if (!await file.exists()) continue;
      final rawName = _baseName(raw);
      final safeName = PathSanitizer.sanitizeFileName(rawName);
      final size = await file.length();
      items.add(
        PendingSendItem(
          localPath: file.path,
          metadata: TransferItemMetadata(
            id: _uuid.v4(),
            fileName: safeName,
            relativePath: safeName,
            size: size,
            mimeType: inferMimeType(safeName),
          ),
        ),
      );
    }
    return items;
  }

  /// Phân tích danh sách Map từ SAF / Drag-Drop / Clipboard Android thành [PendingSendItem].
  static List<PendingSendItem> parseAndroidItems(List<Object?>? raw) =>
      _parseAndroidPickedListStatic(raw);

  List<PendingSendItem> _parseAndroidPickedList(List<Object?>? raw) =>
      _parseAndroidPickedListStatic(raw);

  static List<PendingSendItem> _parseAndroidPickedListStatic(
    List<Object?>? raw,
  ) {
    if (raw == null || raw.isEmpty) return const [];
    final items = <PendingSendItem>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final path = entry['path'] as String?;
      final rawName = entry['name'] as String?;
      final rawRel = entry['relativePath'] as String?;
      final sizeNum = entry['size'] as num?;
      final mime = entry['mimeType'] as String?;
      if (path == null || path.isEmpty || rawName == null || rawName.isEmpty) {
        continue;
      }
      final safeName = PathSanitizer.sanitizeFileName(rawName);
      final safeRel = PathSanitizer.sanitizeRelativePath(
        rawRel,
        fallbackFileName: safeName,
      );
      final size = sizeNum?.toInt() ?? File(path).lengthSync();
      items.add(
        PendingSendItem(
          localPath: path,
          metadata: TransferItemMetadata(
            id: _uuid.v4(),
            fileName: safeName,
            relativePath: safeRel,
            size: size,
            mimeType: (mime == null || mime.isEmpty)
                ? inferMimeType(safeName)
                : mime,
          ),
        ),
      );
    }
    return items;
  }

  Future<List<PendingSendItem>> _itemsFromDesktopFilePaths(
    List<Object?>? rawPaths,
  ) async {
    if (rawPaths == null || rawPaths.isEmpty) return const [];
    final items = <PendingSendItem>[];
    for (final entry in rawPaths) {
      if (entry is! String || entry.isEmpty) continue;
      final file = File(entry);
      if (!await file.exists()) continue;
      final rawName = _baseName(entry);
      final safeName = PathSanitizer.sanitizeFileName(rawName);
      final size = await file.length();
      items.add(
        PendingSendItem(
          localPath: file.path,
          metadata: TransferItemMetadata(
            id: _uuid.v4(),
            fileName: safeName,
            relativePath: safeName,
            size: size,
            mimeType: inferMimeType(safeName),
          ),
        ),
      );
    }
    return items;
  }

  /// Duyệt đệ quy thư mục desktop (macOS/Windows), bỏ qua file rác hệ thống và symlink.
  static Future<List<PendingSendItem>> collectFolderItems(
    Directory rootDir, {
    int maxFiles = AppConstants.maxTransferFiles,
  }) async {
    if (!await rootDir.exists()) return const [];
    final rootPath = rootDir.path.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    final rootName = PathSanitizer.sanitizeFileName(
      _baseName(rootPath),
      fallback: 'Folder',
    );

    final items = <PendingSendItem>[];
    await for (final entity
        in rootDir.list(recursive: true, followLinks: false)) {
      if (items.length >= maxFiles) break;
      if (entity is! File) continue;

      final name = _baseName(entity.path);
      if (_isIgnoredSystemFile(name)) continue;

      final normalizedFile = entity.path.replaceAll('\\', '/');
      final subPath = normalizedFile.startsWith('$rootPath/')
          ? normalizedFile.substring(rootPath.length + 1)
          : name;

      final safeName = PathSanitizer.sanitizeFileName(name);
      final safeRel = PathSanitizer.sanitizeRelativePath(
        '$rootName/$subPath',
        fallbackFileName: safeName,
      );
      final size = await entity.length();

      items.add(
        PendingSendItem(
          localPath: entity.path,
          metadata: TransferItemMetadata(
            id: _uuid.v4(),
            fileName: safeName,
            relativePath: safeRel,
            size: size,
            mimeType: inferMimeType(safeName),
          ),
        ),
      );
    }
    return items;
  }

  static bool _isIgnoredSystemFile(String name) {
    final lower = name.toLowerCase();
    return lower == '.ds_store' || lower == 'thumbs.db' || lower == 'desktop.ini';
  }

  static String _baseName(String path) {
    final normalized = path.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  /// Suy đoán MIME type cơ bản theo phần mở rộng file cho desktop (không phụ thuộc thư viện ngoài).
  static String inferMimeType(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) {
      return 'application/octet-stream';
    }
    switch (fileName.substring(dot + 1).toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'heic':
        return 'image/heic';
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'pdf':
        return 'application/pdf';
      case 'txt':
      case 'md':
      case 'csv':
        return 'text/plain';
      case 'json':
        return 'application/json';
      case 'zip':
        return 'application/zip';
      case 'apk':
        return 'application/vnd.android.package-archive';
      case 'dmg':
        return 'application/x-apple-diskimage';
      case 'exe':
        return 'application/vnd.microsoft.portable-executable';
      default:
        return 'application/octet-stream';
    }
  }

  @override
  Future<Directory> createIncomingTempDir(String sessionId) async {
    final base = await getTemporaryDirectory();
    final safeId = PathSanitizer.sanitizeFileName(sessionId, fallback: 'session');
    final dir = Directory(
      '${base.path}${Platform.pathSeparator}yun_connect_incoming${Platform.pathSeparator}$safeId',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  @override
  Future<String> saveReceivedFile({
    required File tempFile,
    required String relativePath,
    required String fileName,
    required String mimeType,
    String? saveDirectory,
  }) async {
    final safeRel = PathSanitizer.sanitizeRelativePath(
      relativePath,
      fallbackFileName: fileName,
    );
    final split = PathSanitizer.splitRelativePath(safeRel);

    if (Platform.isAndroid) {
      final savedLabel = await _channel.invokeMethod<String>(
        'saveToDownloads',
        <String, Object?>{
          'tempPath': tempFile.path,
          'subDir': split.subDir,
          'fileName': split.fileName,
          'mimeType': mimeType,
        },
      );
      if (savedLabel != null && savedLabel.isNotEmpty) {
        return savedLabel;
      }
    }

    // macOS & Windows: ưu tiên thư mục người dùng chọn, mặc định Downloads/YunConnect.
    final customRoot = saveDirectory?.trim();
    final Directory targetRoot;
    if (customRoot != null && customRoot.isNotEmpty) {
      targetRoot = Directory(customRoot);
    } else {
      final downloads = await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      targetRoot = Directory(
        '${downloads.path}${Platform.pathSeparator}YunConnect',
      );
    }
    final dest = await PathSanitizer.uniqueFileInDirectory(targetRoot, safeRel);
    await tempFile.copy(dest.path);
    try {
      await tempFile.delete();
    } catch (_) {}
    return dest.path;
  }

  @override
  Future<void> clearStaging() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('clearStaging');
    } catch (e) {
      logDebug('Không dọn được thư mục staging: $e');
    }
  }
}

/// Triển khai lưu trữ trực tiếp vào một [Directory] cục bộ (dùng cho unit/integration test).
class DirectoryFileStorage implements FileTransferStorage {
  final Directory outputDir;
  final Directory tempRootDir;

  const DirectoryFileStorage({
    required this.outputDir,
    required this.tempRootDir,
  });

  @override
  Future<List<PendingSendItem>> pickFiles() async => const [];

  @override
  Future<List<PendingSendItem>> pickFolder() async => const [];

  @override
  Future<String?> pickSaveDirectory() async => null;

  @override
  Future<NativeClipboardData> readNativeClipboard() async => (
        text: '',
        files: const <PendingSendItem>[],
        sandboxBlockedFiles: false,
      );

  @override
  Future<bool> triggerWindowsClipboardHistory() async => false;

  @override
  Future<void> openSavedFolder({String? path}) async {}

  @override
  Future<Directory> createIncomingTempDir(String sessionId) async {
    final safeId = PathSanitizer.sanitizeFileName(sessionId, fallback: 'session');
    final dir = Directory(
      '${tempRootDir.path}${Platform.pathSeparator}$safeId',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  @override
  Future<String> saveReceivedFile({
    required File tempFile,
    required String relativePath,
    required String fileName,
    required String mimeType,
    String? saveDirectory,
  }) async {
    final safeRel = PathSanitizer.sanitizeRelativePath(
      relativePath,
      fallbackFileName: fileName,
    );
    final dest = await PathSanitizer.uniqueFileInDirectory(outputDir, safeRel);
    await tempFile.copy(dest.path);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }
    return dest.path;
  }

  @override
  Future<void> clearStaging() async {}
}
