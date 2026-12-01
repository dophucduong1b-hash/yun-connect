import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../models/device_info.dart';
import '../../models/transfer/transfer_models.dart';
import '../crypto/cert_service.dart';
import '../discovery/android_multicast_lock.dart';

/// Client gửi file, thư mục và đoạn text qua HTTPS cục bộ với xác thực ghim fingerprint TLS.
///
/// Tối ưu tốc độ truyền LAN:
/// - Tái sử dụng kết nối TLS Keep-Alive xuyên suốt phiên (không bắt tay TLS lại mỗi tệp).
/// - Stream đọc khối 512 KB kết hợp `addStream` để giữ backpressure TCP chuẩn và RAM thấp.
/// - Tải song song tối đa 3 tệp cùng lúc khi gửi nhiều tệp/thư mục.
/// - Bỏ qua đọc file 2 lần để băm SHA-256 bằng Dart thuần trên tệp lớn (> 8 MB) vì TLS AEAD
///   và kiểm tra khớp kích thước byte đã bảo vệ toàn vẹn dữ liệu ở tầng truyền tải.
class TransferSender {
  static const int _chunkSize = 512 * 1024; // 512 KB mỗi lần đọc đĩa
  static const int _inlineHashThresholdBytes = 8 * 1024 * 1024; // 8 MB
  static const int _maxConcurrentUploads = 3;

  final Duration connectTimeout;
  final Duration approvalTimeout;

  HttpClient? _sessionClient;
  bool _cancelled = false;
  String? _activeSessionId;
  DeviceInfo? _activeTarget;

  TransferSender({
    this.connectTimeout = const Duration(seconds: 5),
    this.approvalTimeout = const Duration(seconds: 65),
  });

  /// Hủy phiên gửi hiện tại ngay lập tức và báo cho máy nhận dọn tài nguyên.
  Future<void> cancel() async {
    _cancelled = true;
    final client = _sessionClient;
    _sessionClient = null;
    client?.close(force: true);

    final target = _activeTarget;
    final sessionId = _activeSessionId;
    if (target != null && target.ip != null) {
      await _notifyCancel(target, sessionId);
    }
  }

  /// Thực hiện trọn vẹn quy trình:
  /// 1. `POST /api/v1/prepare-upload` (chờ người nhận bấm Chấp nhận)
  /// 2. Stream song song tối đa 3 tệp qua kết nối HTTPS Keep-Alive đã ghim fingerprint
  Future<TransferProgress> send({
    required DeviceInfo selfInfo,
    required DeviceInfo target,
    required List<PendingSendItem> items,
    required void Function(TransferProgress progress) onProgress,
  }) async {
    final targetIp = target.ip;
    if (targetIp == null || targetIp.isEmpty) {
      throw const DeviceUnreachableException('Thiết bị đích không có địa chỉ IP.');
    }
    if (items.isEmpty) {
      throw const ProtocolException('Chưa chọn mục nào để gửi.');
    }

    _cancelled = false;
    _activeTarget = target;
    _activeSessionId = null;

    final metadataList = items.map((e) => e.metadata).toList(growable: false);
    final totalBytes =
        metadataList.fold<int>(0, (sum, item) => sum + item.size);

    var currentProgress = TransferProgress(
      sessionId: '',
      direction: TransferDirection.send,
      peer: target,
      status: TransferStatus.waitingApproval,
      items: metadataList,
      totalFiles: items.length,
      totalBytes: totalBytes,
    );
    onProgress(currentProgress);

    String? mismatchedActual;
    final client = _createPinnedClient(
      target.fingerprint,
      (actual) => mismatchedActual = actual,
    );
    _sessionClient = client;

    await AndroidMulticastLock.acquireWifiLock();

    try {
      final prepareReq = PrepareUploadRequest(
        info: selfInfo,
        files: {for (final item in items) item.metadata.id: item.metadata},
      );

      final prepareResp = await _prepareUpload(
        client,
        target,
        prepareReq,
        () => mismatchedActual,
      );
      if (_cancelled) {
        throw const TransferCancelledException();
      }

      _activeSessionId = prepareResp.sessionId;
      final startedAt = DateTime.now();
      var completedBytes = 0;
      var completedFiles = 0;
      final inFlightBytes = <String, int>{};
      var lastEmit = DateTime.fromMillisecondsSinceEpoch(0);

      void emit({String? currentFileName, bool force = false}) {
        final now = DateTime.now();
        if (!force && now.difference(lastEmit).inMilliseconds < 140) return;
        lastEmit = now;

        var totalSent = completedBytes;
        for (final v in inFlightBytes.values) {
          totalSent += v;
        }
        final elapsedSec =
            now.difference(startedAt).inMilliseconds / 1000.0;
        final speed = elapsedSec > 0.05 ? totalSent / elapsedSec : 0.0;

        currentProgress = currentProgress.copyWith(
          sessionId: prepareResp.sessionId,
          status: TransferStatus.transferring,
          currentFileName: currentFileName ?? currentProgress.currentFileName,
          completedFiles: completedFiles,
          transferredBytes: totalSent,
          bytesPerSecond: speed,
        );
        onProgress(currentProgress);
      }

      emit(force: true);

      final uploadItems = items
          .where((item) => (prepareResp.files[item.metadata.id] ?? '').isNotEmpty)
          .toList(growable: false);

      final workerCount = min(_maxConcurrentUploads, uploadItems.length);
      var nextIndex = 0;
      Object? firstError;
      StackTrace? firstStack;

      Future<void> runWorker() async {
        while (true) {
          if (_cancelled || firstError != null) return;
          if (nextIndex >= uploadItems.length) return;
          final item = uploadItems[nextIndex++];
          final token = prepareResp.files[item.metadata.id]!;

          inFlightBytes[item.metadata.id] = 0;
          emit(currentFileName: item.metadata.fileName, force: true);

          try {
            await _uploadSingleItem(
              client: client,
              target: target,
              sessionId: prepareResp.sessionId,
              token: token,
              item: item,
              getMismatchedActual: () => mismatchedActual,
              onBytesSent: (sentForFile) {
                inFlightBytes[item.metadata.id] = sentForFile;
                emit(currentFileName: item.metadata.fileName);
              },
            );
            inFlightBytes.remove(item.metadata.id);
            completedBytes += item.metadata.size;
            completedFiles += 1;
            emit(currentFileName: item.metadata.fileName, force: true);
          } catch (e, st) {
            inFlightBytes.remove(item.metadata.id);
            if (firstError == null) {
              firstError = e;
              firstStack = st;
            }
            return;
          }
        }
      }

      await Future.wait(
        List<Future<void>>.generate(workerCount, (_) => runWorker()),
      );

      if (firstError != null) {
        Error.throwWithStackTrace(firstError!, firstStack!);
      }
      if (_cancelled) {
        throw const TransferCancelledException();
      }

      final elapsedSec =
          DateTime.now().difference(startedAt).inMilliseconds / 1000.0;
      final finalSpeed = elapsedSec > 0.05 ? totalBytes / elapsedSec : 0.0;

      currentProgress = currentProgress.copyWith(
        sessionId: prepareResp.sessionId,
        status: TransferStatus.completed,
        completedFiles: items.length,
        transferredBytes: totalBytes,
        bytesPerSecond: finalSpeed,
      );
      onProgress(currentProgress);
      return currentProgress;
    } on TransferDeclinedException catch (e) {
      final failed = currentProgress.copyWith(
        status: TransferStatus.declined,
        errorMessage: e.message,
      );
      onProgress(failed);
      rethrow;
    } on TransferCancelledException catch (e) {
      final cancelled = currentProgress.copyWith(
        status: TransferStatus.cancelled,
        errorMessage: e.message,
      );
      onProgress(cancelled);
      rethrow;
    } catch (e) {
      final failed = currentProgress.copyWith(
        status: _cancelled ? TransferStatus.cancelled : TransferStatus.failed,
        errorMessage: e.toString(),
      );
      onProgress(failed);
      if (_cancelled) {
        throw const TransferCancelledException();
      }
      rethrow;
    } finally {
      if (identical(_sessionClient, client)) {
        _sessionClient = null;
      }
      client.close(force: true);
      _activeSessionId = null;
      _activeTarget = null;
      await AndroidMulticastLock.releaseWifiLock();
    }
  }

  HttpClient _createPinnedClient(
    String expectedFingerprint,
    void Function(String actual) onMismatch,
  ) {
    final client = HttpClient(
      context: SecurityContext(withTrustedRoots: false),
    );
    client.connectionTimeout = connectTimeout;
    client.maxConnectionsPerHost = _maxConcurrentUploads + 1;
    client.idleTimeout = const Duration(seconds: 30);
    client.badCertificateCallback =
        (X509Certificate cert, String host, int port) {
      final actual = CertService.fingerprintFromDer(cert.der);
      if (actual != expectedFingerprint) {
        onMismatch(actual);
        return false;
      }
      return true;
    };
    return client;
  }

  Future<PrepareUploadResponse> _prepareUpload(
    HttpClient client,
    DeviceInfo target,
    PrepareUploadRequest payload,
    String? Function() getMismatchedActual,
  ) async {
    try {
      final uri = Uri(
        scheme: 'https',
        host: target.ip!,
        port: target.port,
        path: '${AppConstants.apiPrefix}/prepare-upload',
      );
      final req = await client.postUrl(uri).timeout(connectTimeout);
      final encoded = utf8.encode(jsonEncode(payload.toJson()));
      req.headers.contentType = ContentType.json;
      req.contentLength = encoded.length;
      req.add(encoded);

      final resp = await req.close().timeout(approvalTimeout);
      final bodyBytes = await _readBoundedBytes(resp, 64 * 1024);
      final bodyText = utf8.decode(bodyBytes, allowMalformed: true);

      if (resp.statusCode == HttpStatus.forbidden) {
        throw const TransferDeclinedException();
      }
      if (resp.statusCode == HttpStatus.conflict) {
        throw const TransferBusyException();
      }
      if (resp.statusCode == HttpStatus.requestTimeout) {
        throw const DeviceUnreachableException(
          'Hết thời gian chờ người nhận phản hồi.',
        );
      }
      if (resp.statusCode != HttpStatus.ok) {
        throw ProtocolException(
          'prepare-upload thất bại (${resp.statusCode}): $bodyText',
        );
      }

      final decoded = jsonDecode(bodyText);
      if (decoded is! Map<String, dynamic>) {
        throw const ProtocolException('Phản hồi prepare-upload không hợp lệ.');
      }
      return PrepareUploadResponse.fromJson(decoded);
    } on HandshakeException catch (e) {
      final mismatched = getMismatchedActual();
      if (mismatched != null) {
        throw FingerprintMismatchException(
          'Chứng chỉ TLS của thiết bị nhận không khớp fingerprint đã ghim.',
          expected: target.fingerprint,
          actual: mismatched,
        );
      }
      throw DeviceUnreachableException('Lỗi bắt tay TLS.', cause: e);
    } on TimeoutException catch (e) {
      throw DeviceUnreachableException('Hết thời gian kết nối.', cause: e);
    } on SocketException catch (e) {
      if (_cancelled) throw const TransferCancelledException();
      throw DeviceUnreachableException('Không kết nối được tới máy nhận.', cause: e);
    } on HttpException catch (e) {
      if (_cancelled) throw const TransferCancelledException();
      throw DeviceUnreachableException('Lỗi kết nối HTTP.', cause: e);
    }
  }

  Future<void> _uploadSingleItem({
    required HttpClient client,
    required DeviceInfo target,
    required String sessionId,
    required String token,
    required PendingSendItem item,
    required String? Function() getMismatchedActual,
    required void Function(int sentForFile) onBytesSent,
  }) async {
    String? fileHash;
    final int contentLength;
    Uint8List? textBytes;

    if (item.isText) {
      textBytes = Uint8List.fromList(utf8.encode(item.textContent!));
      contentLength = textBytes.length;
      fileHash = sha256.convert(textBytes).toString();
    } else {
      final file = File(item.localPath!);
      contentLength = await file.length();
      // Tệp nhỏ <= 8MB gửi kèm SHA-256; tệp lớn stream trực tiếp 1 lượt qua TLS AEAD để đạt tốc độ tối đa.
      if (contentLength <= _inlineHashThresholdBytes) {
        fileHash = await _computeFileSha256(file);
      }
    }

    try {
      final uri = Uri(
        scheme: 'https',
        host: target.ip!,
        port: target.port,
        path: '${AppConstants.apiPrefix}/upload',
        queryParameters: {
          'sessionId': sessionId,
          'fileId': item.metadata.id,
          'token': token,
        },
      );

      final req = await client.postUrl(uri).timeout(connectTimeout);
      req.headers.contentType = ContentType.binary;
      if (fileHash != null) {
        req.headers.set('x-yunconnect-sha256', fileHash);
      }
      req.contentLength = contentLength;

      if (textBytes != null) {
        req.add(textBytes);
        onBytesSent(textBytes.length);
      } else {
        final file = File(item.localPath!);
        await req.addStream(_readLargeChunks(file, onBytesSent));
      }

      final resp = await req.close().timeout(AppConstants.uploadIdleTimeout);
      final bodyBytes = await _readBoundedBytes(resp, 32 * 1024);

      if (resp.statusCode == HttpStatus.conflict) {
        throw const TransferCancelledException();
      }
      if (resp.statusCode != HttpStatus.ok) {
        final msg = utf8.decode(bodyBytes, allowMalformed: true);
        throw ProtocolException(
          'Tải lên ${item.metadata.fileName} thất bại (${resp.statusCode}): $msg',
        );
      }
    } on HandshakeException catch (e) {
      final mismatched = getMismatchedActual();
      if (mismatched != null) {
        throw FingerprintMismatchException(
          'Chứng chỉ TLS thay đổi giữa phiên truyền!',
          expected: target.fingerprint,
          actual: mismatched,
        );
      }
      throw DeviceUnreachableException('Lỗi TLS khi truyền dữ liệu.', cause: e);
    } on SocketException catch (e) {
      if (_cancelled) throw const TransferCancelledException();
      throw DeviceUnreachableException('Mất kết nối trong khi truyền.', cause: e);
    } on HttpException catch (e) {
      if (_cancelled) throw const TransferCancelledException();
      throw DeviceUnreachableException('Lỗi HTTP trong khi truyền.', cause: e);
    }
  }

  /// Đọc tệp theo khối 512 KB để giảm số lần syscall và giữ backpressure TCP chuẩn qua `addStream`.
  Stream<List<int>> _readLargeChunks(
    File file,
    void Function(int sentForFile) onBytesSent,
  ) async* {
    final raf = await file.open();
    var sent = 0;
    try {
      while (true) {
        if (_cancelled) {
          throw const TransferCancelledException();
        }
        final chunk = await raf.read(_chunkSize);
        if (chunk.isEmpty) break;
        sent += chunk.length;
        onBytesSent(sent);
        yield chunk;
      }
    } finally {
      await raf.close();
    }
  }

  Future<void> _notifyCancel(DeviceInfo target, String? sessionId) async {
    final client = _createPinnedClient(target.fingerprint, (_) {});
    try {
      final uri = Uri(
        scheme: 'https',
        host: target.ip!,
        port: target.port,
        path: '${AppConstants.apiPrefix}/cancel',
        queryParameters:
            sessionId != null ? {'sessionId': sessionId} : const {},
      );
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 2));
      final resp = await req.close().timeout(const Duration(seconds: 2));
      await resp.drain<void>();
    } catch (_) {
      // Best-effort cancel notification.
    } finally {
      client.close(force: true);
    }
  }

  static Future<String> _computeFileSha256(File file) async {
    Digest? digest;
    final digestSink = _DigestSink((d) => digest = d);
    final hashSink = sha256.startChunkedConversion(digestSink);
    final raf = await file.open();
    try {
      while (true) {
        final chunk = await raf.read(_chunkSize);
        if (chunk.isEmpty) break;
        hashSink.add(chunk);
      }
    } finally {
      await raf.close();
    }
    hashSink.close();
    return digest!.toString();
  }

  static Future<List<int>> _readBoundedBytes(
    Stream<List<int>> stream,
    int maxBytes,
  ) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (builder.length + chunk.length > maxBytes) {
        throw ProtocolException('Phản hồi vượt quá $maxBytes bytes.');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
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
