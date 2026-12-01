import '../core/errors.dart';
import 'device_type.dart';

/// Thông tin định danh của một thiết bị trên mạng LAN (trả về bởi GET /api/v1/info).
class DeviceInfo {
  static final RegExp fingerprintRegex = RegExp(r'^[0-9a-f]{64}$');

  final String alias;
  final DeviceType deviceType;

  /// SHA-256 của chứng chỉ DER ở dạng hex chữ thường (64 ký tự).
  final String fingerprint;
  final int port;
  final String protocolVersion;

  /// Địa chỉ IP cục bộ của thiết bị sau khi phát hiện; KHÔNG serialize vào /info.
  final String? ip;

  const DeviceInfo({
    required this.alias,
    required this.deviceType,
    required this.fingerprint,
    required this.port,
    required this.protocolVersion,
    this.ip,
  });

  /// Kiểm tra dữ liệu hợp lệ dùng chung cho cả DeviceInfo và MulticastMessage.
  static ({
    String alias,
    DeviceType deviceType,
    String fingerprint,
    int port,
    String protocolVersion,
  }) parseCommonFields(Map<String, dynamic> json) {
    final rawAlias = json['alias'];
    if (rawAlias is! String || rawAlias.trim().isEmpty || rawAlias.length > 64) {
      throw const ProtocolException(
        'Trường "alias" phải là chuỗi dài 1..64 ký tự.',
      );
    }

    final rawFingerprint = json['fingerprint'];
    if (rawFingerprint is! String ||
        !fingerprintRegex.hasMatch(rawFingerprint)) {
      throw const ProtocolException(
        'Trường "fingerprint" phải gồm đúng 64 ký tự hex thường.',
      );
    }

    final rawPort = json['port'];
    if (rawPort is! int || rawPort < 1 || rawPort > 65535) {
      throw const ProtocolException(
        'Trường "port" phải là số nguyên trong khoảng 1..65535.',
      );
    }

    final rawVersion = json['protocolVersion'];
    if (rawVersion is! String || rawVersion.isEmpty || rawVersion.length > 16) {
      throw const ProtocolException(
        'Trường "protocolVersion" phải là chuỗi không rỗng.',
      );
    }

    return (
      alias: rawAlias,
      deviceType: DeviceType.fromString(json['deviceType']),
      fingerprint: rawFingerprint,
      port: rawPort,
      protocolVersion: rawVersion,
    );
  }

  factory DeviceInfo.fromJson(Map<String, dynamic> json, {String? ip}) {
    final fields = parseCommonFields(json);
    return DeviceInfo(
      alias: fields.alias,
      deviceType: fields.deviceType,
      fingerprint: fields.fingerprint,
      port: fields.port,
      protocolVersion: fields.protocolVersion,
      ip: ip,
    );
  }

  /// Xuất JSON cho endpoint /api/v1/info (không kèm [ip]).
  Map<String, dynamic> toJson() => {
        'alias': alias,
        'deviceType': deviceType.toJson(),
        'fingerprint': fingerprint,
        'port': port,
        'protocolVersion': protocolVersion,
      };

  /// Mã ngắn 8 ký tự dạng `XXXX-XXXX` để người dùng đối chiếu bằng mắt.
  String get shortCode {
    final upper = fingerprint.substring(0, 8).toUpperCase();
    return '${upper.substring(0, 4)}-${upper.substring(4, 8)}';
  }

  DeviceInfo copyWith({
    String? alias,
    DeviceType? deviceType,
    String? fingerprint,
    int? port,
    String? protocolVersion,
    String? ip,
  }) {
    return DeviceInfo(
      alias: alias ?? this.alias,
      deviceType: deviceType ?? this.deviceType,
      fingerprint: fingerprint ?? this.fingerprint,
      port: port ?? this.port,
      protocolVersion: protocolVersion ?? this.protocolVersion,
      ip: ip ?? this.ip,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DeviceInfo &&
        other.alias == alias &&
        other.deviceType == deviceType &&
        other.fingerprint == fingerprint &&
        other.port == port &&
        other.protocolVersion == protocolVersion &&
        other.ip == ip;
  }

  @override
  int get hashCode => Object.hash(
        alias,
        deviceType,
        fingerprint,
        port,
        protocolVersion,
        ip,
      );
}
