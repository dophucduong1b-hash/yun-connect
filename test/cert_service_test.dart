import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/services/crypto/cert_service.dart';
import 'package:yun_connect/services/storage/key_value_store.dart';

void main() {
  test('CertService sinh identity mới và đọc lại cùng fingerprint ở lần sau',
      () async {
    const certService = CertService();
    final store = InMemoryKeyValueStore();

    final first = await certService.loadOrCreate(store);
    expect(first.fingerprint, matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(first.shortCode, matches(RegExp(r'^[0-9A-F]{4}-[0-9A-F]{4}$')));
    expect(first.certPem, contains('BEGIN CERTIFICATE'));
    expect(first.keyPem, contains('PRIVATE KEY'));

    final second = await certService.loadOrCreate(store);
    expect(second.fingerprint, equals(first.fingerprint));
    expect(second.certPem, equals(first.certPem));
    expect(second.keyPem, equals(first.keyPem));
    expect(second.shortCode, equals(first.shortCode));
  });
}
