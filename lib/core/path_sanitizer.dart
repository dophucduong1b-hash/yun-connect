import 'dart:io';

/// Tiện ích làm sạch tên file và đường dẫn tương đối để chống lỗi path traversal.
class PathSanitizer {
  PathSanitizer._();

  static final RegExp _controlAndIllegal = RegExp(r'[\x00-\x1F\x7F<>:"/\\|?*]');
  static const int _maxSegmentLength = 120;
  static const int _maxDepth = 16;

  /// Làm sạch một tên file đơn (không chứa dấu phân cách thư mục).
  static String sanitizeFileName(String raw, {String fallback = 'file'}) {
    var cleaned = raw.trim().replaceAll(_controlAndIllegal, '_');
    // Xóa dấu chấm ở đầu/cuối tránh file ẩn hoặc tên bất hợp lệ trên Windows/Android.
    cleaned = cleaned.replaceAll(RegExp(r'^\.+'), '').replaceAll(RegExp(r'\.+$'), '');
    cleaned = cleaned.trim();
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
      return fallback;
    }
    if (cleaned.length > _maxSegmentLength) {
      final dot = cleaned.lastIndexOf('.');
      if (dot > 0 && cleaned.length - dot <= 16) {
        final ext = cleaned.substring(dot);
        final stem = cleaned.substring(0, _maxSegmentLength - ext.length);
        cleaned = '$stem$ext';
      } else {
        cleaned = cleaned.substring(0, _maxSegmentLength);
      }
    }
    return cleaned;
  }

  /// Làm sạch đường dẫn tương đối (ví dụ `Album/2026/photo.jpg`),
  /// loại bỏ mọi segment `..`, `.`, đường dẫn tuyệt đối hoặc ký tự điều khiển.
  static String sanitizeRelativePath(
    String? rawRelativePath, {
    required String fallbackFileName,
  }) {
    final safeName = sanitizeFileName(fallbackFileName);
    if (rawRelativePath == null || rawRelativePath.trim().isEmpty) {
      return safeName;
    }

    final normalized = rawRelativePath.replaceAll('\\', '/');
    final rawSegments = normalized.split('/');
    final safeSegments = <String>[];

    for (final seg in rawSegments) {
      final trimmed = seg.trim();
      if (trimmed.isEmpty || trimmed == '.' || trimmed == '..') {
        continue;
      }
      // Bỏ qua tiền tố ổ đĩa Windows dạng `C:`
      if (RegExp(r'^[a-zA-Z]:$').hasMatch(trimmed)) {
        continue;
      }
      final cleanSeg = sanitizeFileName(trimmed, fallback: '');
      if (cleanSeg.isEmpty) continue;
      safeSegments.add(cleanSeg);
      if (safeSegments.length >= _maxDepth) break;
    }

    if (safeSegments.isEmpty) {
      return safeName;
    }
    return safeSegments.join('/');
  }

  /// Tách đường dẫn tương đối đã làm sạch thành `(subDir, fileName)`.
  static ({String subDir, String fileName}) splitRelativePath(
    String safeRelativePath,
  ) {
    final parts = safeRelativePath.split('/').where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) {
      return (subDir: '', fileName: 'file');
    }
    if (parts.length == 1) {
      return (subDir: '', fileName: parts.first);
    }
    return (
      subDir: parts.sublist(0, parts.length - 1).join('/'),
      fileName: parts.last,
    );
  }

  /// Tạo đường dẫn file đích duy nhất trong [baseDir] mà không ghi đè file cũ
  /// và bảo đảm nằm hoàn toàn bên trong [baseDir].
  static Future<File> uniqueFileInDirectory(
    Directory baseDir,
    String safeRelativePath,
  ) async {
    final split = splitRelativePath(safeRelativePath);
    final targetDir = split.subDir.isEmpty
        ? baseDir
        : Directory('${baseDir.path}${Platform.pathSeparator}${split.subDir.replaceAll('/', Platform.pathSeparator)}');
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final baseName = split.fileName;
    final dot = baseName.lastIndexOf('.');
    final hasExt = dot > 0 && dot < baseName.length - 1;
    final stem = hasExt ? baseName.substring(0, dot) : baseName;
    final ext = hasExt ? baseName.substring(dot) : '';

    var candidate = File('${targetDir.path}${Platform.pathSeparator}$baseName');
    var counter = 1;
    while (await candidate.exists()) {
      candidate = File(
        '${targetDir.path}${Platform.pathSeparator}$stem ($counter)$ext',
      );
      counter++;
    }
    return candidate;
  }

  /// Định dạng kích thước byte thân thiện cho UI (B, KB, MB, GB).
  static String formatBytes(int bytes) {
    if (bytes < 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    var value = bytes / 1024;
    var unitIndex = 0;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    final formatted = value >= 100
        ? value.toStringAsFixed(0)
        : value >= 10
            ? value.toStringAsFixed(1)
            : value.toStringAsFixed(2);
    return '$formatted ${units[unitIndex]}';
  }
}
