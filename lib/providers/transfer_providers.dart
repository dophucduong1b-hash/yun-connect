import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/constants.dart';
import '../core/errors.dart';
import '../core/logger.dart';
import '../models/device_info.dart';
import '../models/transfer/transfer_history.dart';
import '../models/transfer/transfer_models.dart';
import '../services/client/transfer_sender.dart';
import '../services/rust/rust_core_bridge.dart';
import '../services/server/transfer_receiver.dart';
import '../services/storage/android_file_bridge.dart';
import '../services/storage/history_repo.dart';
import 'app_providers.dart';

/// Cầu nối chọn và lưu file đa nền tảng (Android SAF, macOS NSOpenPanel, Windows IFileOpenDialog).
final fileTransferStorageProvider = Provider<FileTransferStorage>((ref) {
  return const AndroidFileBridge();
});

/// Kho lưu trữ lịch sử truyền nội bộ.
final historyRepoProvider = FutureProvider<HistoryRepo>((ref) {
  return HistoryRepo.create();
});

final historyProvider =
    AsyncNotifierProvider<HistoryNotifier, List<TransferHistoryEntry>>(
  HistoryNotifier.new,
);

class HistoryNotifier extends AsyncNotifier<List<TransferHistoryEntry>> {
  @override
  Future<List<TransferHistoryEntry>> build() async {
    final repo = await ref.watch(historyRepoProvider.future);
    return repo.load();
  }

  Future<void> record(TransferHistoryEntry entry) async {
    try {
      final repo = await ref.read(historyRepoProvider.future);
      final updated = await repo.add(entry);
      state = AsyncData(updated);
    } catch (e) {
      logDebug('Không lưu được lịch sử truyền: $e');
    }
  }

  Future<void> remove(String id) async {
    final repo = await ref.read(historyRepoProvider.future);
    final updated = await repo.remove(id);
    state = AsyncData(updated);
  }

  Future<void> clear() async {
    final repo = await ref.read(historyRepoProvider.future);
    await repo.clear();
    state = const AsyncData(<TransferHistoryEntry>[]);
  }
}

/// Trạng thái hàng đợi các mục (file, thư mục, văn bản, liên kết) chờ gửi.
class SendQueueState {
  final List<PendingSendItem> items;
  final bool isPicking;

  const SendQueueState({
    this.items = const [],
    this.isPicking = false,
  });

  int get totalBytes =>
      items.fold<int>(0, (sum, item) => sum + item.metadata.size);

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;

  SendQueueState copyWith({
    List<PendingSendItem>? items,
    bool? isPicking,
  }) {
    return SendQueueState(
      items: items ?? this.items,
      isPicking: isPicking ?? this.isPicking,
    );
  }
}

final sendQueueProvider =
    NotifierProvider<SendQueueNotifier, SendQueueState>(SendQueueNotifier.new);

class SendQueueNotifier extends Notifier<SendQueueState> {
  static const Uuid _uuid = Uuid();

  @override
  SendQueueState build() => const SendQueueState();

  Future<List<PendingSendItem>> pickFiles() async {
    if (state.isPicking) return const [];
    state = state.copyWith(isPicking: true);
    try {
      final storage = ref.read(fileTransferStorageProvider);
      final picked = await storage.pickFiles();
      if (picked.isNotEmpty) {
        state = state.copyWith(
          items: [...state.items, ...picked],
          isPicking: false,
        );
      } else {
        state = state.copyWith(isPicking: false);
      }
      return picked;
    } catch (e) {
      logDebug('Lỗi chọn file: $e');
      state = state.copyWith(isPicking: false);
      rethrow;
    }
  }

  Future<List<PendingSendItem>> pickFolder() async {
    if (state.isPicking) return const [];
    state = state.copyWith(isPicking: true);
    try {
      final storage = ref.read(fileTransferStorageProvider);
      final picked = await storage.pickFolder();
      if (picked.isNotEmpty) {
        state = state.copyWith(
          items: [...state.items, ...picked],
          isPicking: false,
        );
      } else {
        state = state.copyWith(isPicking: false);
      }
      return picked;
    } catch (e) {
      logDebug('Lỗi chọn thư mục: $e');
      state = state.copyWith(isPicking: false);
      rethrow;
    }
  }

  /// Kiểm tra nhanh xem chuỗi văn bản có dạng liên kết URL hay không.
  static bool looksLikeUrl(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || RegExp(r'\s').hasMatch(trimmed)) return false;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('www.')) {
      return true;
    }
    return RegExp(
      r'^[a-z0-9-]+(\.[a-z0-9-]+)+(:\d+)?(/.*)?$',
      caseSensitive: false,
    ).hasMatch(trimmed);
  }

  /// Tạo một mục gửi văn bản hoặc liên kết (URL) — tự nhận diện URL nếu không chỉ định [isLink].
  static PendingSendItem buildTextItem(
    String rawText, {
    bool? isLink,
  }) {
    final text = rawText.trim();
    final resolvedIsLink = isLink ?? looksLikeUrl(text);
    final bytes = utf8.encode(text);
    final runes = text.runes;
    final preview =
        runes.length > 200 ? '${String.fromCharCodes(runes.take(200))}…' : text;
    return PendingSendItem(
      textContent: text,
      metadata: TransferItemMetadata(
        id: _uuid.v4(),
        fileName: resolvedIsLink ? 'link.txt' : 'text.txt',
        relativePath: resolvedIsLink ? 'link.txt' : 'text.txt',
        size: bytes.length,
        mimeType: resolvedIsLink ? 'text/uri-list' : 'text/plain',
        isText: true,
        preview: preview,
      ),
    );
  }

  PendingSendItem addText(String rawText, {bool? isLink}) {
    final item = buildTextItem(rawText, isLink: isLink);
    state = state.copyWith(items: [...state.items, item]);
    return item;
  }

  void addItems(List<PendingSendItem> newItems) {
    if (newItems.isEmpty) return;
    state = state.copyWith(items: [...state.items, ...newItems]);
  }

  /// Tiếp nhận danh sách tệp/thư mục kéo thả từ hệ điều hành (macOS/Windows paths hoặc Android maps).
  Future<int> addDroppedPaths(List<Object?> raw) async {
    if (raw.isEmpty) return 0;
    final List<PendingSendItem> parsed;
    if (raw.first is Map) {
      parsed = AndroidFileBridge.parseAndroidItems(raw);
    } else {
      final paths = raw.whereType<String>().toList(growable: false);
      parsed = await AndroidFileBridge.itemsFromDesktopPaths(paths);
    }
    if (parsed.isNotEmpty) {
      addItems(parsed);
    }
    return parsed.length;
  }

  void removeItem(String id) {
    final next = state.items.where((e) => e.metadata.id != id).toList();
    state = state.copyWith(items: next);
    if (next.isEmpty) {
      unawaited(ref.read(fileTransferStorageProvider).clearStaging());
    }
  }

  void clear() {
    state = const SendQueueState();
    unawaited(ref.read(fileTransferStorageProvider).clearStaging());
  }
}

/// Trạng thái UI toàn cục cho yêu cầu đến và phiên gửi/nhận đang hoạt động.
class TransferUiState {
  final IncomingTransferRequest? incomingRequest;
  final TransferProgress? activeProgress;

  const TransferUiState({
    this.incomingRequest,
    this.activeProgress,
  });

  TransferUiState copyWith({
    IncomingTransferRequest? incomingRequest,
    bool clearIncoming = false,
    TransferProgress? activeProgress,
    bool clearProgress = false,
  }) {
    return TransferUiState(
      incomingRequest:
          clearIncoming ? null : (incomingRequest ?? this.incomingRequest),
      activeProgress:
          clearProgress ? null : (activeProgress ?? this.activeProgress),
    );
  }
}

final transferControllerProvider =
    NotifierProvider<TransferController, TransferUiState>(
  TransferController.new,
);

/// Instance [TransferReceiver] dùng chung cho HTTPS server.
final transferReceiverProvider = Provider<TransferReceiver>((ref) {
  final storage = ref.watch(fileTransferStorageProvider);
  final controller = ref.read(transferControllerProvider.notifier);
  return TransferReceiver(
    storage: storage,
    onIncomingRequest: controller.setIncomingRequest,
    onRequestDismissed: controller.clearIncomingRequest,
    onProgress: controller.updateReceiveProgress,
    shouldAutoAccept: () =>
        ref.read(settingsProvider).valueOrNull?.autoAccept ?? false,
    saveDirectoryProvider: () =>
        ref.read(settingsProvider).valueOrNull?.saveDirectory,
  );
});

class TransferController extends Notifier<TransferUiState> {
  static const Uuid _uuid = Uuid();
  TransferSender? _activeSender;
  StreamSubscription<RustCoreEvent>? _rustEventSub;
  bool _rustSendActive = false;
  bool _clearQueueOnRustSendComplete = true;
  String? _pendingRustSentText;
  final Set<String> _recordedSessionKeys = <String>{};

  @override
  TransferUiState build() {
    _rustEventSub?.cancel();
    if (RustCoreBridge.instance.isAvailable) {
      _rustEventSub = RustCoreBridge.instance.events.listen(_onRustEvent);
    }
    ref.onDispose(() {
      unawaited(_rustEventSub?.cancel());
      unawaited(_activeSender?.cancel());
    });
    return const TransferUiState();
  }

  void _onRustEvent(RustCoreEvent event) {
    if (event.type == 'incoming_request') {
      final rawSender = event.raw['sender'];
      final rawItems = event.raw['items'];
      if (rawSender is! Map<String, dynamic> || rawItems is! List) return;
      final peer = RustCoreBridge.parsePeer(rawSender);
      final items = rawItems
          .whereType<Map<String, dynamic>>()
          .map(RustCoreBridge.parseItem)
          .toList(growable: false);
      final totalBytes = (event.raw['totalBytes'] as num?)?.toInt() ?? 0;
      final source = switch (event.source) {
        'quickshare' => IncomingTransferSource.quickshare,
        'webdrop' => IncomingTransferSource.webdrop,
        _ => IncomingTransferSource.yunzy,
      };
      final reqId = event.requestId;
      setIncomingRequest(
        IncomingTransferRequest(
          requestId: reqId,
          sender: peer,
          items: items,
          totalBytes: totalBytes,
          source: source,
          pinCode: event.pinCode,
          respond: (accepted) {
            RustCoreBridge.instance.respondIncoming(reqId, accepted);
          },
        ),
      );
      return;
    }

    if (event.type == 'request_dismissed') {
      clearIncomingRequest(event.requestId);
      return;
    }

    if (event.type == 'transfer_progress') {
      final rawPeer = event.raw['peer'];
      final rawItems = event.raw['items'];
      if (rawPeer is! Map<String, dynamic> || rawItems is! List) return;

      final peer = RustCoreBridge.parsePeer(rawPeer);
      final items = rawItems
          .whereType<Map<String, dynamic>>()
          .map(RustCoreBridge.parseItem)
          .toList(growable: false);
      final direction = event.direction == 'send'
          ? TransferDirection.send
          : TransferDirection.receive;
      final status = RustCoreBridge.parseStatus(event.statusRaw);
      final receivedTexts = (event.raw['receivedTexts'] as List?)
              ?.whereType<String>()
              .toList(growable: false) ??
          const <String>[];

      final progress = TransferProgress(
        sessionId: event.sessionId,
        direction: direction,
        peer: peer,
        status: status,
        items: items,
        currentFileName: event.raw['currentFileName'] as String?,
        completedFiles: (event.raw['completedFiles'] as num?)?.toInt() ?? 0,
        totalFiles: (event.raw['totalFiles'] as num?)?.toInt() ?? items.length,
        transferredBytes:
            (event.raw['transferredBytes'] as num?)?.toInt() ?? 0,
        totalBytes: (event.raw['totalBytes'] as num?)?.toInt() ?? 0,
        bytesPerSecond:
            (event.raw['bytesPerSecond'] as num?)?.toDouble() ?? 0.0,
        errorMessage: event.raw['errorMessage'] as String?,
        receivedTexts: receivedTexts,
      );

      if (direction == TransferDirection.receive &&
          status == TransferStatus.completed) {
        final rawSaved = (event.raw['savedTempItems'] as List?)
                ?.whereType<Map<String, dynamic>>()
                .map(RustSavedTempItem.fromJson)
                .toList(growable: false) ??
            const <RustSavedTempItem>[];
        if (rawSaved.any((e) => e.tempPath != null)) {
          unawaited(_finalizeRustReceivedFiles(progress, rawSaved));
          return;
        }
      }

      state = state.copyWith(activeProgress: progress);

      if (direction == TransferDirection.send && progress.isFinished) {
        _rustSendActive = false;
        if (status == TransferStatus.completed && _clearQueueOnRustSendComplete) {
          ref.read(sendQueueProvider.notifier).clear();
        }
        _recordHistoryOnce(
          progress,
          overrideText: _pendingRustSentText,
        );
        _pendingRustSentText = null;
      } else if (progress.isFinished) {
        _recordHistoryOnce(progress);
      }
    }
  }

  Future<void> _finalizeRustReceivedFiles(
    TransferProgress progress,
    List<RustSavedTempItem> tempItems,
  ) async {
    final storage = ref.read(fileTransferStorageProvider);
    final saveDir = ref.read(settingsProvider).valueOrNull?.saveDirectory;
    final savedPaths = <String>[];
    Directory? parentTempDir;

    try {
      for (final item in tempItems) {
        final tPath = item.tempPath;
        if (tPath == null || tPath.isEmpty) continue;
        final file = File(tPath);
        parentTempDir ??= file.parent;
        if (await file.exists()) {
          final saved = await storage.saveReceivedFile(
            tempFile: file,
            relativePath: item.relativePath,
            fileName: item.fileName,
            mimeType: item.mimeType,
            saveDirectory: saveDir,
          );
          savedPaths.add(saved);
        }
      }
    } catch (e) {
      logDebug('Lỗi xuất file nhận từ Rust sang Downloads: $e');
    } finally {
      if (parentTempDir != null && await parentTempDir.exists()) {
        try {
          await parentTempDir.delete(recursive: true);
        } catch (_) {}
      }
    }

    final finalProgress = progress.copyWith(savedPaths: savedPaths);
    state = state.copyWith(activeProgress: finalProgress);
    _recordHistoryOnce(finalProgress);
  }

  void setIncomingRequest(IncomingTransferRequest request) {
    state = state.copyWith(incomingRequest: request);
  }

  void clearIncomingRequest(String requestId) {
    if (state.incomingRequest?.requestId == requestId) {
      state = state.copyWith(clearIncoming: true);
    }
  }

  void updateReceiveProgress(TransferProgress progress) {
    state = state.copyWith(activeProgress: progress);
    if (progress.isFinished) {
      _recordHistoryOnce(progress);
    }
  }

  void respondIncoming(bool accepted) {
    final req = state.incomingRequest;
    if (req == null) return;
    state = state.copyWith(clearIncoming: true);
    if (!accepted) {
      unawaited(
        ref.read(historyProvider.notifier).record(
              TransferHistoryEntry(
                id: _uuid.v4(),
                timestamp: DateTime.now(),
                direction: TransferDirection.receive,
                peerAlias: req.sender.alias,
                peerShortCode: req.sender.shortCode,
                status: TransferStatus.declined,
                itemCount: req.items.length,
                totalBytes: req.totalBytes,
                fileNames: req.items
                    .take(10)
                    .map((e) => e.fileName)
                    .toList(growable: false),
                textContent: req.isTextOnly ? req.items.first.preview : null,
              ),
            ),
      );
    }
    req.respond(accepted);
  }

  Future<void> sendTo({
    required DeviceInfo target,
    required List<PendingSendItem> items,
    bool clearQueueOnSuccess = true,
  }) async {
    if (items.isEmpty) return;
    if (_activeSender != null || _rustSendActive) return;

    final identity = ref.read(identityProvider).valueOrNull ??
        await ref.read(identityProvider.future);
    final settings = ref.read(settingsProvider).valueOrNull ??
        await ref.read(settingsProvider.future);
    if (identity == null || settings == null) {
      logDebug('Bỏ qua sendTo vì identity hoặc settings chưa sẵn sàng.');
      return;
    }

    final selfInfo = DeviceInfo(
      alias: settings.alias,
      deviceType: currentDeviceType(),
      fingerprint: identity.fingerprint,
      port: settings.port,
      protocolVersion: AppConstants.protocolVersion,
    );

    final sentTextJoined = items
        .where((e) => e.isText && e.textContent != null)
        .map((e) => e.textContent!)
        .join('\n\n');

    if (RustCoreBridge.instance.isAvailable) {
      _rustSendActive = true;
      _clearQueueOnRustSendComplete = clearQueueOnSuccess;
      _pendingRustSentText =
          sentTextJoined.isNotEmpty ? sentTextJoined : null;
      final res = RustCoreBridge.instance.startSend(
        selfInfo: selfInfo,
        target: target,
        items: items,
      );
      if (!res.startsWith('ERR:')) {
        return;
      }
      _rustSendActive = false;
      _pendingRustSentText = null;
    }

    final sender = TransferSender();
    _activeSender = sender;
    TransferProgress? lastProgress;

    try {
      await sender.send(
        selfInfo: selfInfo,
        target: target,
        items: items,
        onProgress: (progress) {
          lastProgress = progress;
          state = state.copyWith(activeProgress: progress);
        },
      );
      if (clearQueueOnSuccess) {
        ref.read(sendQueueProvider.notifier).clear();
      }
    } on TransferDeclinedException {
      // Đã cập nhật trạng thái TransferStatus.declined qua onProgress.
    } on TransferCancelledException {
      // Đã cập nhật trạng thái TransferStatus.cancelled qua onProgress.
    } catch (e) {
      logDebug('Gửi tới ${target.alias} thất bại: $e');
      if (lastProgress == null || !lastProgress!.isFinished) {
        final failed = TransferProgress(
          sessionId: '',
          direction: TransferDirection.send,
          peer: target,
          status: TransferStatus.failed,
          items: items.map((item) => item.metadata).toList(growable: false),
          totalFiles: items.length,
          totalBytes: items.fold<int>(0, (s, item) => s + item.metadata.size),
          errorMessage: e.toString(),
        );
        lastProgress = failed;
        state = state.copyWith(activeProgress: failed);
      }
    } finally {
      if (identical(_activeSender, sender)) {
        _activeSender = null;
      }
      final finalProg = lastProgress;
      if (finalProg != null && finalProg.isFinished) {
        _recordHistoryOnce(
          finalProg,
          overrideText: sentTextJoined.isNotEmpty ? sentTextJoined : null,
        );
      }
    }
  }

  void _recordHistoryOnce(
    TransferProgress progress, {
    String? overrideText,
  }) {
    final key =
        '${progress.direction.name}:${progress.sessionId.isEmpty ? _uuid.v4() : progress.sessionId}';
    if (!_recordedSessionKeys.add(key)) return;

    final text = overrideText ??
        (progress.receivedTexts.isNotEmpty
            ? progress.receivedTexts.join('\n\n')
            : null);

    unawaited(
      ref.read(historyProvider.notifier).record(
            TransferHistoryEntry(
              id: _uuid.v4(),
              timestamp: DateTime.now(),
              direction: progress.direction,
              peerAlias: progress.peer.alias,
              peerShortCode: progress.peer.shortCode,
              status: progress.status,
              itemCount: progress.totalFiles,
              totalBytes: progress.totalBytes,
              fileNames: progress.items
                  .take(10)
                  .map((e) => e.relativePath)
                  .toList(growable: false),
              textContent: text,
              savedPaths: progress.savedPaths.take(10).toList(growable: false),
            ),
          ),
    );
  }

  Future<void> cancelActive() async {
    if (_rustSendActive) {
      RustCoreBridge.instance.cancelSend();
      return;
    }
    final sender = _activeSender;
    if (sender != null) {
      await sender.cancel();
      return;
    }
    RustCoreBridge.instance.cancelReceive();
    await ref.read(transferReceiverProvider).cancelActive();
  }

  void dismissProgress() {
    state = state.copyWith(clearProgress: true);
  }
}
