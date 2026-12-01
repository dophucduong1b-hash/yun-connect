import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/transfer/transfer_models.dart';
import '../services/storage/android_file_bridge.dart';
import 'transfer_providers.dart';

/// Một mục trong lịch sử Clipboard cục bộ để người dùng chọn tự do trước khi gửi.
class ClipboardEntry {
  final String id;
  final String? text;
  final List<PendingSendItem> files;
  final DateTime capturedAt;
  final bool isCurrentSystem;

  const ClipboardEntry({
    required this.id,
    this.text,
    this.files = const [],
    required this.capturedAt,
    this.isCurrentSystem = false,
  });

  bool get hasFiles => files.isNotEmpty;
  bool get isLink =>
      text != null && text!.isNotEmpty && SendQueueNotifier.looksLikeUrl(text!);

  int get totalBytes {
    if (files.isNotEmpty) {
      return files.fold<int>(0, (sum, item) => sum + item.metadata.size);
    }
    return text?.length ?? 0;
  }

  String get displayLabel {
    if (files.isNotEmpty) {
      if (files.length == 1) return files.first.metadata.fileName;
      return '${files.first.metadata.fileName} (+${files.length - 1})';
    }
    return text?.replaceAll('\n', ' ') ?? '';
  }

  ClipboardEntry copyWith({bool? isCurrentSystem}) {
    return ClipboardEntry(
      id: id,
      text: text,
      files: files,
      capturedAt: capturedAt,
      isCurrentSystem: isCurrentSystem ?? this.isCurrentSystem,
    );
  }
}

final clipboardHistoryProvider =
    NotifierProvider<ClipboardHistoryNotifier, List<ClipboardEntry>>(
  ClipboardHistoryNotifier.new,
);

/// Quản lý danh sách clipboard thu thập từ hệ thống và hộp dán nhanh trong phiên chạy.
class ClipboardHistoryNotifier extends Notifier<List<ClipboardEntry>> {
  static const Uuid _uuid = Uuid();
  static const int _maxEntries = 25;

  @override
  List<ClipboardEntry> build() => const [];

  /// Đồng bộ clipboard hiện tại từ hệ điều hành (hỗ trợ cả file lẫn văn bản/link).
  /// Trả về `true` nếu phát hiện tệp trong Clipboard bị chặn bởi App Sandbox macOS.
  Future<bool> syncFromSystem(FileTransferStorage storage) async {
    final data = await storage.readNativeClipboard();
    final trimmedText = data.text.trim();
    if (data.files.isEmpty && trimmedText.isEmpty) {
      return data.sandboxBlockedFiles;
    }

    final next = state
        .map((e) => e.isCurrentSystem ? e.copyWith(isCurrentSystem: false) : e)
        .toList();

    if (data.files.isNotEmpty) {
      final fileSig = data.files.map((f) => f.localPath ?? f.metadata.fileName).join('|');
      next.removeWhere(
        (e) =>
            e.files.isNotEmpty &&
            e.files.map((f) => f.localPath ?? f.metadata.fileName).join('|') == fileSig,
      );
      next.insert(
        0,
        ClipboardEntry(
          id: _uuid.v4(),
          files: data.files,
          capturedAt: DateTime.now(),
          isCurrentSystem: true,
        ),
      );
    }

    if (trimmedText.isNotEmpty) {
      next.removeWhere((e) => e.files.isEmpty && e.text == trimmedText);
      next.insert(
        0,
        ClipboardEntry(
          id: _uuid.v4(),
          text: trimmedText,
          capturedAt: DateTime.now(),
          isCurrentSystem: data.files.isEmpty,
        ),
      );
    }

    state = next.take(_maxEntries).toList(growable: false);
    return data.sandboxBlockedFiles && data.files.isEmpty;
  }

  /// Thêm một mục văn bản người dùng vừa dán/nhập trực tiếp trong hộp thoại Clipboard.
  ClipboardEntry? addManualText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final entry = ClipboardEntry(
      id: _uuid.v4(),
      text: trimmed,
      capturedAt: DateTime.now(),
    );
    final next = state
        .where((e) => !(e.files.isEmpty && e.text == trimmed))
        .toList();
    next.insert(0, entry);
    state = next.take(_maxEntries).toList(growable: false);
    return entry;
  }

  List<PendingSendItem> buildSendItems(Iterable<ClipboardEntry> selected) {
    final result = <PendingSendItem>[];
    for (final entry in selected) {
      if (entry.files.isNotEmpty) {
        result.addAll(entry.files);
      } else if (entry.text != null && entry.text!.isNotEmpty) {
        result.add(SendQueueNotifier.buildTextItem(entry.text!));
      }
    }
    return result;
  }
}
