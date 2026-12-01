import 'dart:convert';
import 'dart:io';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';

import '../../core/logger.dart';
import '../storage/key_value_store.dart';

/// Danh tính mật mã của thiết bị gồm cặp khóa, chứng chỉ tự ký và fingerprint SHA-256.
class DeviceIdentity {
  final String certPem;
  final String keyPem;

  /// SHA-256 của chứng chỉ DER ở dạng hex chữ thường (64 ký tự).
  final String fingerprint;

  /// Thuật toán đã dùng để sinh khóa ('EC' hoặc 'RSA').
  final String algorithm;

  const DeviceIdentity({
    required this.certPem,
    required this.keyPem,
    required this.fingerprint,
    required this.algorithm,
  });

  /// Mã ngắn 8 ký tự dạng `XXXX-XXXX` để người dùng đối chiếu trực tiếp.
  String get shortCode {
    final upper = fingerprint.substring(0, 8).toUpperCase();
    return '${upper.substring(0, 4)}-${upper.substring(4, 8)}';
  }

  /// Tạo [SecurityContext] không tin cậy CA hệ thống (chỉ dùng cert tự ký của thiết bị).
  SecurityContext buildContext() {
    final context = SecurityContext(withTrustedRoots: false);
    context.useCertificateChainBytes(utf8.encode(certPem));
    context.usePrivateKeyBytes(utf8.encode(keyPem));
    return context;
  }
}

/// Quản lý việc sinh, lưu trữ và nạp cặp khóa + chứng chỉ tự ký của thiết bị.
class CertService {
  static const String _keyCertPem = 'identity_cert_pem';
  static const String _keyPrivatePem = 'identity_key_pem';
  static const String _keyAlgorithm = 'identity_algorithm';

  const CertService();

  /// Đọc danh tính từ [store]; nếu chưa có hoặc không nạp được thì sinh mới và lưu lại.
  Future<DeviceIdentity> loadOrCreate(KeyValueStore store) async {
    final existingCert = await store.read(_keyCertPem);
    final existingKey = await store.read(_keyPrivatePem);
    final existingAlgo = await store.read(_keyAlgorithm) ?? 'EC';

    if (existingCert != null &&
        existingKey != null &&
        existingCert.isNotEmpty &&
        existingKey.isNotEmpty) {
      try {
        final der = derFromPem(existingCert);
        final fp = fingerprintFromDer(der);
        final identity = DeviceIdentity(
          certPem: existingCert,
          keyPem: existingKey,
          fingerprint: fp,
          algorithm: existingAlgo,
        );
        // Xác minh SecurityContext chấp nhận cặp cert/key đã lưu.
        identity.buildContext();
        return identity;
      } catch (e) {
        logDebug('Chứng chỉ đã lưu không hợp lệ, tiến hành sinh mới: $e');
      }
    }

    final created = _generateIdentity();
    await store.write(_keyCertPem, created.certPem);
    await store.write(_keyPrivatePem, created.keyPem);
    await store.write(_keyAlgorithm, created.algorithm);
    return created;
  }

  DeviceIdentity _generateIdentity() {
    // Ưu tiên sinh khóa EC P-256 vì nhanh và gọn nhẹ.
    try {
      final ecIdentity = _generateEcIdentity();
      ecIdentity.buildContext();
      return ecIdentity;
    } catch (e) {
      logDebug('SecurityContext không nhận khóa EC, chuyển sang RSA 2048: $e');
      final rsaIdentity = _generateRsaIdentity();
      rsaIdentity.buildContext();
      return rsaIdentity;
    }
  }

  DeviceIdentity _generateEcIdentity() {
    final pair = CryptoUtils.generateEcKeyPair();
    final priv = pair.privateKey as ECPrivateKey;
    final pub = pair.publicKey as ECPublicKey;
    final csr = X509Utils.generateEccCsrPem({'CN': 'YunConnect'}, priv, pub);
    final certPem = X509Utils.generateSelfSignedCertificate(priv, csr, 3650);
    final keyPem = CryptoUtils.encodeEcPrivateKeyToPem(priv);
    final fp = fingerprintFromDer(derFromPem(certPem));
    return DeviceIdentity(
      certPem: certPem,
      keyPem: keyPem,
      fingerprint: fp,
      algorithm: 'EC',
    );
  }

  DeviceIdentity _generateRsaIdentity() {
    final pair = CryptoUtils.generateRSAKeyPair(keySize: 2048);
    final priv = pair.privateKey as RSAPrivateKey;
    final pub = pair.publicKey as RSAPublicKey;
    final csr = X509Utils.generateRsaCsrPem({'CN': 'YunConnect'}, priv, pub);
    final certPem = X509Utils.generateSelfSignedCertificate(priv, csr, 3650);
    final keyPem = CryptoUtils.encodeRSAPrivateKeyToPem(priv);
    final fp = fingerprintFromDer(derFromPem(certPem));
    return DeviceIdentity(
      certPem: certPem,
      keyPem: keyPem,
      fingerprint: fp,
      algorithm: 'RSA',
    );
  }

  /// Tính SHA-256 dạng hex chữ thường từ dữ liệu DER của chứng chỉ X.509.
  static String fingerprintFromDer(List<int> der) {
    return sha256.convert(der).toString().toLowerCase();
  }

  /// Giải mã phần DER từ chuỗi chứng chỉ PEM.
  static List<int> derFromPem(String pem) {
    final lines = pem
        .split(RegExp(r'\r?\n'))
        .where((line) => line.isNotEmpty && !line.startsWith('-----'))
        .join();
    if (lines.isEmpty) {
      throw const FormatException('PEM không chứa dữ liệu chứng chỉ.');
    }
    return base64Decode(lines);
  }
}
