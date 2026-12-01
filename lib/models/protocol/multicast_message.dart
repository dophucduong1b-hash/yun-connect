import '../../core/errors.dart';
import '../device_info.dart';
import '../device_type.dart';

/// Loại gói tin UDP multicast trong giai đoạn discovery.
enum MulticastMessageType {
  announce,
  reply;

  static MulticastMessageType fromString(Object? value) {
    switch (value) {
      case 'announce':
        return MulticastMessageType.announce;
      case 'reply':
        return MulticastMessageType.reply;
      default:
        throw const ProtocolException(
          'Trường "type" chỉ chấp nhận "announce" hoặc "reply".',
        );
    }
  }
}

/// Gói tin JSON phát qua UDP multicast (224.0.0.168:53318).
class MulticastMessage {
  final MulticastMessageType type;
  final String alias;
  final DeviceType deviceType;
  final String fingerprint;
  final int port;
  final String protocolVersion;

  const MulticastMessage({
    required this.type,
    required this.alias,
    required this.deviceType,
    required this.fingerprint,
    required this.port,
    required this.protocolVersion,
  });

  factory MulticastMessage.fromDeviceInfo(
    DeviceInfo info, {
    required MulticastMessageType type,
  }) {
    return MulticastMessage(
      type: type,
      alias: info.alias,
      deviceType: info.deviceType,
      fingerprint: info.fingerprint,
      port: info.port,
      protocolVersion: info.protocolVersion,
    );
  }

  factory MulticastMessage.fromJson(Map<String, dynamic> json) {
    final type = MulticastMessageType.fromString(json['type']);
    final fields = DeviceInfo.parseCommonFields(json);
    return MulticastMessage(
      type: type,
      alias: fields.alias,
      deviceType: fields.deviceType,
      fingerprint: fields.fingerprint,
      port: fields.port,
      protocolVersion: fields.protocolVersion,
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'alias': alias,
        'deviceType': deviceType.toJson(),
        'fingerprint': fingerprint,
        'port': port,
        'protocolVersion': protocolVersion,
      };
}
