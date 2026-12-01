import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/core/errors.dart';
import 'package:yun_connect/models/device_info.dart';
import 'package:yun_connect/models/device_type.dart';
import 'package:yun_connect/models/protocol/multicast_message.dart';

void main() {
  const validFp =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  group('DeviceInfo protocol parsing', () {
    test('round-trip JSON giữ nguyên dữ liệu và không serialize ip', () {
      const info = DeviceInfo(
        alias: 'LaptopTest',
        deviceType: DeviceType.desktop,
        fingerprint: validFp,
        port: 53318,
        protocolVersion: '1',
        ip: '192.168.1.10',
      );

      final json = info.toJson();
      expect(json.containsKey('ip'), isFalse);

      final parsed = DeviceInfo.fromJson(json, ip: '192.168.1.10');
      expect(parsed, equals(info));
      expect(parsed.shortCode, equals('0123-4567'));
    });

    test('deviceType lạ chuyển về unknown', () {
      final parsed = DeviceInfo.fromJson({
        'alias': 'SmartTV',
        'deviceType': 'fridge_os',
        'fingerprint': validFp,
        'port': 53318,
        'protocolVersion': '1',
      });
      expect(parsed.deviceType, DeviceType.unknown);
    });

    test('ném ProtocolException khi alias rỗng hoặc quá dài', () {
      expect(
        () => DeviceInfo.fromJson({
          'alias': '   ',
          'deviceType': 'desktop',
          'fingerprint': validFp,
          'port': 53318,
          'protocolVersion': '1',
        }),
        throwsA(isA<ProtocolException>()),
      );

      expect(
        () => DeviceInfo.fromJson({
          'alias': 'a' * 65,
          'deviceType': 'desktop',
          'fingerprint': validFp,
          'port': 53318,
          'protocolVersion': '1',
        }),
        throwsA(isA<ProtocolException>()),
      );
    });

    test('ném ProtocolException khi fingerprint sai định dạng', () {
      expect(
        () => DeviceInfo.fromJson({
          'alias': 'May1',
          'deviceType': 'mobile',
          'fingerprint': validFp.toUpperCase(), // phải là chữ thường
          'port': 53318,
          'protocolVersion': '1',
        }),
        throwsA(isA<ProtocolException>()),
      );

      expect(
        () => DeviceInfo.fromJson({
          'alias': 'May1',
          'deviceType': 'mobile',
          'fingerprint': 'abc123',
          'port': 53318,
          'protocolVersion': '1',
        }),
        throwsA(isA<ProtocolException>()),
      );
    });

    test('ném ProtocolException khi port ngoài khoảng hoặc sai kiểu', () {
      for (final badPort in <Object?>[0, -1, 65536, '53318', null]) {
        expect(
          () => DeviceInfo.fromJson({
            'alias': 'May1',
            'deviceType': 'mobile',
            'fingerprint': validFp,
            'port': badPort,
            'protocolVersion': '1',
          }),
          throwsA(isA<ProtocolException>()),
        );
      }
    });
  });

  group('MulticastMessage protocol parsing', () {
    test('round-trip announce và reply', () {
      const msg = MulticastMessage(
        type: MulticastMessageType.announce,
        alias: 'PhoneA',
        deviceType: DeviceType.mobile,
        fingerprint: validFp,
        port: 53318,
        protocolVersion: '1',
      );

      final parsed = MulticastMessage.fromJson(msg.toJson());
      expect(parsed.type, MulticastMessageType.announce);
      expect(parsed.alias, 'PhoneA');
      expect(parsed.deviceType, DeviceType.mobile);
      expect(parsed.fingerprint, validFp);
      expect(parsed.port, 53318);
    });

    test('ném ProtocolException khi type multicast không hợp lệ', () {
      expect(
        () => MulticastMessage.fromJson({
          'type': 'ping',
          'alias': 'PhoneA',
          'deviceType': 'mobile',
          'fingerprint': validFp,
          'port': 53318,
          'protocolVersion': '1',
        }),
        throwsA(isA<ProtocolException>()),
      );
    });
  });
}
