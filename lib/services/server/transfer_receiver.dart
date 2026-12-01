import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../core/logger.dart';
import '../../core/path_sanitizer.dart';
import '../../models/device_info.dart';
import '../../models/transfer/transfer_models.dart';
import '../discovery/android_multicast_lock.dart';
import '../storage/android_file_bridge.dart';
import 'router.dart';

/// Quản lý phía nhận (Server) cho 3 endpoint:
/// - `POST /api/v1/prepare-upload`
/// - `POST /api/v1/upload?sessionId=...&fileId=...&token=...`
/// - `POST /api/v1/cancel?sessionId=...`
///
/// Hỗ trợ tải song song nhiều tệp trong cùng 1 phiên để tối đa băng thông LAN.
class TransferReceiver {
  final FileTransferStorage storage;
  final Duration approvalTimeout;
  final void Function(IncomingTransferRequest request)? onIncomingRequest;
  final void Function(String requestId)? onRequestDismissed;
  final void Function(TransferProgress progress)? onProgress;
  final bool Function()? shouldAutoAccept;
  final String? Function()? saveDirectoryProvider;

  static const Uuid _uuid = Uuid();
  final Random _random = Random.secure();

  _PendingApproval? _pendingApproval;
  _ReceiveSession? _activeSession;

  TransferReceiver({
    required this.storage,
    this.approvalTimeout = AppConstants.prepareApprovalTimeout,
    this.onIncomingRequest,
    this.onRequestDismissed,
    this.onProgress,
    this.shouldAutoAccept,
    this.saveDirectoryProvider,
  });

  /// Đăng ký các route truyền file vào [MiniRouter] của HTTPS server.
  void registerRoutes(MiniRouter router) {
    router.post('${AppConstants.apiPrefix}/prepare-upload', _handlePrepare);
    router.post('${AppConstants.apiPrefix}/upload', _handleUpload);
    router.post('${AppConstants.apiPrefix}/cancel', _handleCancel);
  }

  /// Hủy chủ động từ giao diện người nhận (từ chối hoặc dừng phiên đang tải).
  Future<void> cancelActive() async {
    final pending = _pendingApproval;
    if (pending != null && !pending.completer.isCompleted) {
      pending.completer.complete(false);
    }

    final session = _activeSession;
    if (session != null) {
      session.cancelled = true;
      session.tokens.clear();
      _emitProgress(
        session.buildProgress(status: TransferStatus.cancelled),
      );
      _activeSession = null;
      await AndroidMulticastLock.releaseWifiLock();
      await _safeDeleteDir(session.tempDir);
    }
  }

  Future<void> _handlePrepare(HttpRequest request) async {
    if (_pendingApproval != null || _activeSession != null) {
      await MiniRouter.writeJson(
        request.response,
        HttpStatus.conflict,
        {'error': 'busy'},
      );
      return;
    }

    PrepareUploadRequest payload;
    try {
      final bytes = await _readBoundedBytes(
        request,
        AppConstants.maxPrepareBodyBytes,
      );
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const ProtocolException('Body prepare-upload phải là JSON object.');
      }
      payload = PrepareUploadRequest.fromJson(
        decoded,
        senderIp: request.connectionInfo?.remoteAddress.address,
        maxFiles: AppConstants.maxTransferFiles,
      );
    } on ProtocolException catch (e) {
      await MiniRouter.writeJson(
        request.response,
        HttpStatus.badRequest,
        {'error': 'invalid_request', 'message': e.message},
      );
      return;
    } on FormatException catch (e) {
      await MiniRouter.writeJson(
        request.response,
        HttpStatus.badRequest,
        {'error': 'invalid_json', 'message': e.message},
      );
      return;
    }

    final requestId = _uuid.v4();
    final completer = Completer<bool>();
    final pending = _PendingApproval(requestId: requestId, completer: completer);
    _pendingApproval = pending;

    final items = payload.files.values.toList(growable: false);
    final incoming = IncomingTransferRequest(
      requestId: requestId,
      sender: payload.info,
      items: items,
      totalBytes: payload.totalBytes,
      respond: (accepted) {
        if (!completer.isCompleted) {
          completer.complete(accepted);
        }
      },
    );

    if (shouldAutoAccept?.call() == true) {
      completer.complete(true);
    } else if (onIncomingRequest == null) {
      completer.complete(false);
    } else {
      onIncomingRequest!(incoming);
    }

    bool accepted;
    try {
      accepted = await completer.future.timeout(approvalTimeout);
    } on TimeoutException {
      _clearPending(requestId);
      await MiniRouter.writeJson(
        request.response,
        HttpStatus.requestTimeout,
        {'error': 'timeout'},
      );
      return;
    }

    _clearPending(requestId);

    if (!accepted) {
      await MiniRouter.writeJson(
        request.response,
        HttpStatus.forbidden,
        {'error': 'declined'},
      );
      return;
    }

    final sessionId = _uuid.v4();
    final tokens = <String, String>{};
    for (final item in items) {
      tokens[item.id] = _generateToken();
    }

    final tempDir = items.any((item) => !item.isText)
        ? await storage.createIncomingTempDir(sessionId)
        : null;
    final session = _ReceiveSession(
      sessionId: sessionId,
      sender: payload.info,
      files: Map<String, TransferItemMetadata>.from(payload.files),
      tokens: tokens,
      tempDir: tempDir,
      startedAt: DateTime.now(),
    );
    _activeSession = session;
    await AndroidMulticastLock.acquireWifiLock();

    _emitProgress(session.buildProgress(status: TransferStatus.transferring));

    await MiniRouter.writeJson(
      request.response,
      HttpStatus.ok,
      PrepareUploadResponse(
        sessionId: sessionId,
        files: Map<String, String>.from(tokens),
      ).toJson(),
    );
  }

  Future<void> _handleUpload(HttpRequest request) async {
    final sessionId = request.uri.queryParameters['sessionId'];
    final fileId = request.uri.queryParameters['fileId'];
    final token = request.uri.queryParameters['token'];

    final session = _activeSession;
    if (session == null ||
        session.cancelled ||
        sessionId == null ||
        fileId == null ||
        token == null ||
        session.sessionId != sessionId) {
      await MiniRouter.writeJson(
        request.response,
        HttpStatus.forbidden,
        {'error': 'invalid_session'},
      );
      return;
    }

    final expectedToken = session.tokens[fileId];
    final item = session.files[fileId];
    if (expectedToken == null ||
        item == null ||
        !_constantTimeEquals(expectedToken, token)) {
      await MiniRouter.writeJson(
        request.response,
        HttpStatus.forbidden,
        {'error': 'invalid_token'},
      );
      return;
    }

    // Token dùng một lần: xóa ngay khi bắt đầu upload để chống replay.
    session.tokens.remove(fileId);
    session.currentFileName = item.fileName;
    session.inFlightBytes[fileId] = 0;

    final expectedSha256 =
        request.headers.value('x-yunconnect-sha256')?.trim().toLowerCase();
    final verifyHash = expectedSha256 != null && expectedSha256.isNotEmpty;

    IOSink? sink;
    File? tempFile;
    BytesBuilder? textBuilder;
    if (item.isText) {
      textBuilder = BytesBuilder(copy: false);
    } else {
      final sessionTempDir =
          session.tempDir ?? await storage.createIncomingTempDir(session.sessionId);
      final safePartName = '${PathSanitizer.sanitizeFileName(fileId)}.part';
      tempFile = File(
        '${sessionTempDir.path}${Platform.pathSeparator}$safePartName',
      );
    }

    Digest? computedDigest;
    ByteConversionSink? hashSink;
    if (verifyHash) {
      final digestSink = _DigestSink((d) => computedDigest = d);
      hashSink = sha256.startChunkedConversion(digestSink);
    }

    var receivedForFile = 0;

    try {
      sink = tempFile?.openWrite();

      await for (final chunk
          in request.timeout(AppConstants.uploadIdleTimeout)) {
        if (session.cancelled) {
          throw const TransferCancelledException();
        }
        receivedForFile += chunk.length;
        if (receivedForFile > item.size) {
          throw IntegrityException(
            'File ${item.fileName} vượt quá kích thước khai báo (${item.size} bytes).',
          );
        }
        if (textBuilder != null) {
          textBuilder.add(chunk);
        } else {
          sink!.add(chunk);
        }
        hashSink?.add(chunk);
        session.inFlightBytes[fileId] = receivedForFile;

        final now = DateTime.now();
        if (now.difference(session.lastEmit).inMilliseconds >= 140) {
          session.lastEmit = now;
          _emitProgress(
            session.buildProgress(status: TransferStatus.transferring),
          );
        }
      }

      if (sink != null) {
        await sink.flush();
        await sink.close();
        sink = null;
      }
      hashSink?.close();

      if (session.cancelled) {
        throw const TransferCancelledException();
      }

      if (receivedForFile != item.size) {
        throw IntegrityException(
          'Kích thước file ${item.fileName} không khớp ($receivedForFile / ${item.size}).',
        );
      }

      final actualHash = computedDigest?.toString() ?? '';
      if (verifyHash && actualHash != expectedSha256) {
        throw IntegrityException(
          'Mã kiểm tra SHA-256 của ${item.fileName} không khớp.',
        );
      }

      if (textBuilder != null) {
        final content = utf8.decode(
          textBuilder.takeBytes(),
          allowMalformed: true,
        );
        session.receivedTexts.add(content);
      } else {
        final savedPath = await storage.saveReceivedFile(
          tempFile: tempFile!,
          relativePath: item.relativePath,
          fileName: item.fileName,
          mimeType: item.mimeType,
          saveDirectory: saveDirectoryProvider?.call(),
        );
        session.savedPaths.add(savedPath);
      }

      session.inFlightBytes.remove(fileId);
      session.completedBytes += receivedForFile;
      session.completedFiles += 1;

      final allDone = session.completedFiles >= session.files.length;
      if (allDone) {
        _activeSession = null;
        _emitProgress(session.buildProgress(status: TransferStatus.completed));
      } else {
        _emitProgress(
          session.buildProgress(status: TransferStatus.transferring),
        );
      }

      await MiniRouter.writeJson(
        request.response,
        HttpStatus.ok,
        {
          'status': 'ok',
          if (verifyHash) 'sha256': actualHash,
        },
      );

      if (allDone) {
        await AndroidMulticastLock.releaseWifiLock();
        await _safeDeleteDir(session.tempDir);
      }
    } on TransferCancelledException {
      session.inFlightBytes.remove(fileId);
      await _cleanupFailedPart(sink, tempFile);
      await MiniRouter.writeJson(
        request.response,
        HttpStatus.conflict,
        {'error': 'cancelled'},
      );
    } on IntegrityException catch (e) {
      session.inFlightBytes.remove(fileId);
      await _cleanupFailedPart(sink, tempFile);
      session.cancelled = true;
      session.tokens.clear();
      _emitProgress(
        session.buildProgress(
          status: TransferStatus.failed,
          errorMessage: e.message,
        ),
      );
      _activeSession = null;
      await AndroidMulticastLock.releaseWifiLock();
      await _safeDeleteDir(session.tempDir);
      await MiniRouter.writeJson(
        request.response,
        HttpStatus.badRequest,
        {'error': 'integrity_mismatch', 'message': e.message},
      );
    } catch (e) {
      session.inFlightBytes.remove(fileId);
      await _cleanupFailedPart(sink, tempFile);
      if (!session.cancelled) {
        session.cancelled = true;
        session.tokens.clear();
        _emitProgress(
          session.buildProgress(
            status: TransferStatus.failed,
            errorMessage: e.toString(),
          ),
        );
        _activeSession = null;
        await AndroidMulticastLock.releaseWifiLock();
        await _safeDeleteDir(session.tempDir);
      }
      logDebug('Lỗi nhận file ${item.fileName}: $e');
      try {
        await MiniRouter.writeJson(
          request.response,
          HttpStatus.internalServerError,
          {'error': 'upload_failed'},
        );
      } catch (_) {}
    }
  }

  Future<void> _handleCancel(HttpRequest request) async {
    final sessionId = request.uri.queryParameters['sessionId'];

    final pending = _pendingApproval;
    if (pending != null && (sessionId == null || sessionId.isEmpty)) {
      if (!pending.completer.isCompleted) {
        pending.completer.complete(false);
      }
      _clearPending(pending.requestId);
    }

    final session = _activeSession;
    if (session != null &&
        (sessionId == null ||
            sessionId.isEmpty ||
            session.sessionId == sessionId)) {
      session.cancelled = true;
      session.tokens.clear();
      _emitProgress(session.buildProgress(status: TransferStatus.cancelled));
      _activeSession = null;
      await AndroidMulticastLock.releaseWifiLock();
      await _safeDeleteDir(session.tempDir);
    }

    await MiniRouter.writeJson(
      request.response,
      HttpStatus.ok,
      {'status': 'cancelled'},
    );
  }

  void _clearPending(String requestId) {
    if (_pendingApproval?.requestId == requestId) {
      _pendingApproval = null;
      onRequestDismissed?.call(requestId);
    }
  }

  void _emitProgress(TransferProgress progress) {
    onProgress?.call(progress);
  }

  String _generateToken() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static Future<List<int>> _readBoundedBytes(
    Stream<List<int>> stream,
    int maxBytes,
  ) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (builder.length + chunk.length > maxBytes) {
        throw ProtocolException('Body vượt quá giới hạn $maxBytes bytes.');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  static Future<void> _cleanupFailedPart(IOSink? sink, File? tempFile) async {
    try {
      await sink?.close();
    } catch (_) {}
    try {
      if (tempFile != null && await tempFile.exists()) {
        await tempFile.delete();
      }
    } catch (_) {}
  }

  static Future<void> _safeDeleteDir(Directory? dir) async {
    if (dir == null) return;
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}

class _PendingApproval {
  final String requestId;
  final Completer<bool> completer;

  const _PendingApproval({
    required this.requestId,
    required this.completer,
  });
}

class _ReceiveSession {
  final String sessionId;
  final DeviceInfo sender;
  final Map<String, TransferItemMetadata> files;
  final Map<String, String> tokens;
  final Directory? tempDir;
  final DateTime startedAt;

  String? currentFileName;
  int completedFiles = 0;
  int completedBytes = 0;
  final Map<String, int> inFlightBytes = <String, int>{};
  DateTime lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
  bool cancelled = false;
  final List<String> receivedTexts = <String>[];
  final List<String> savedPaths = <String>[];

  _ReceiveSession({
    required this.sessionId,
    required this.sender,
    required this.files,
    required this.tokens,
    required this.tempDir,
    required this.startedAt,
  });

  int get totalBytes =>
      files.values.fold<int>(0, (sum, item) => sum + item.size);

  int get currentTransferredBytes {
    var sum = completedBytes;
    for (final v in inFlightBytes.values) {
      sum += v;
    }
    return sum;
  }

  TransferProgress buildProgress({
    required TransferStatus status,
    String? errorMessage,
  }) {
    final transferred = currentTransferredBytes;
    final elapsedSec =
        DateTime.now().difference(startedAt).inMilliseconds / 1000.0;
    final speed = elapsedSec > 0.05 ? transferred / elapsedSec : 0.0;

    return TransferProgress(
      sessionId: sessionId,
      direction: TransferDirection.receive,
      peer: sender,
      status: status,
      items: files.values.toList(growable: false),
      currentFileName: currentFileName,
      completedFiles: completedFiles,
      totalFiles: files.length,
      transferredBytes: transferred,
      totalBytes: totalBytes,
      bytesPerSecond: speed,
      errorMessage: errorMessage,
      receivedTexts: List<String>.unmodifiable(receivedTexts),
      savedPaths: List<String>.unmodifiable(savedPaths),
    );
  }
}

class _DigestSink implements Sink<Digest> {
  final void Function(Digest value) _onValue;

  _DigestSink(this._onValue);

  @override
  void add(Digest data) => _onValue(data);

  @override
  void close() {}
}
