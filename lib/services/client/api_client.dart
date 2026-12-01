import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/constants.dart';
import '../../core/errors.dart';
import '../../models/device_info.dart';
import '../crypto/cert_service.dart';

/// Client HTTPS dùng để hỏi thông tin thiết bị và giao tiếp với máy chủ YunConnect khác.
/// Giai đoạn 1 chỉ xác thực server qua fingerprint SHA-256 (chưa dùng mTLS).
class LanApiClient {
  final Duration connectionTimeout;

  LanApiClient({
    this.connectionTimeout = const Duration(seconds: 2),
  });

  /// Gọi GET /api/v1/info tới [ip]:[port] và đối chiếu fingerprint chứng chỉ TLS.
  Future<DeviceInfo> fetchInfo(
    String ip,
    int port, {
    String? expectedFingerprint,
    Duration? timeout,
  }) async {
    final effectiveTimeout = timeout ?? connectionTimeout;
    final client = HttpClient(
      context: SecurityContext(withTrustedRoots: false),
    );
    client.connectionTimeout = effectiveTimeout;

    String? observedFingerprint;
    bool rejectedByPin = false;

    client.badCertificateCallback =
        (X509Certificate cert, String host, int certPort) {
      final actual = CertService.fingerprintFromDer(cert.der);
      observedFingerprint = actual;
      if (expectedFingerprint != null && actual != expectedFingerprint) {
        rejectedByPin = true;
        return false;
      }
      return true;
    };

    try {
      final uri = Uri(
        scheme: 'https',
        host: ip,
        port: port,
        path: '${AppConstants.apiPrefix}/info',
      );
      final request = await client.getUrl(uri).timeout(effectiveTimeout);
      final response = await request.close().timeout(effectiveTimeout);

      if (response.statusCode != HttpStatus.ok) {
        throw ProtocolException(
          'Endpoint /info trả về mã trạng thái ${response.statusCode}.',
        );
      }

      final bodyBytes = await _readBoundedBytes(
        response,
        AppConstants.maxInfoBodyBytes,
      ).timeout(effectiveTimeout);

      final decoded = jsonDecode(utf8.decode(bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const ProtocolException('Phản hồi /info phải là JSON object.');
      }

      final info = DeviceInfo.fromJson(decoded, ip: ip);

      // Đối chiếu fingerprint thực tế của TLS handshake với fingerprint khai báo trong JSON.
      if (observedFingerprint == null ||
          observedFingerprint != info.fingerprint) {
        throw FingerprintMismatchException(
          'Fingerprint chứng chỉ TLS không khớp với thông tin /info.',
          expected: info.fingerprint,
          actual: observedFingerprint,
        );
      }
      if (expectedFingerprint != null &&
          info.fingerprint != expectedFingerprint) {
        throw FingerprintMismatchException(
          'Fingerprint của thiết bị không khớp với giá trị kỳ vọng.',
          expected: expectedFingerprint,
          actual: info.fingerprint,
        );
      }

      return info;
    } on FingerprintMismatchException {
      rethrow;
    } on ProtocolException {
      rethrow;
    } on HandshakeException catch (e) {
      if (rejectedByPin) {
        throw FingerprintMismatchException(
          'Chứng chỉ TLS của thiết bị không khớp với fingerprint kỳ vọng.',
          expected: expectedFingerprint,
          actual: observedFingerprint,
        );
      }
      throw DeviceUnreachableException('Lỗi bắt tay TLS tới $ip:$port', cause: e);
    } on FormatException catch (e) {
      throw ProtocolException('JSON không hợp lệ: ${e.message}');
    } on TimeoutException catch (e) {
      throw DeviceUnreachableException(
        'Hết thời gian kết nối tới $ip:$port',
        cause: e,
      );
    } on SocketException catch (e) {
      throw DeviceUnreachableException(
        'Không thể kết nối tới $ip:$port',
        cause: e,
      );
    } on HttpException catch (e) {
      throw DeviceUnreachableException(
        'Lỗi HTTP khi kết nối tới $ip:$port',
        cause: e,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Đọc tối đa [maxBytes] byte từ stream phản hồi để tránh bị tràn bộ nhớ.
  static Future<List<int>> _readBoundedBytes(
    Stream<List<int>> stream,
    int maxBytes,
  ) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (builder.length + chunk.length > maxBytes) {
        throw const ProtocolException('Kích thước phản hồi /info vượt quá 64KB.');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }
}
