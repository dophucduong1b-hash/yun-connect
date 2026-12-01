import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/core/constants.dart';
import 'package:yun_connect/core/errors.dart';
import 'package:yun_connect/models/device_info.dart';
import 'package:yun_connect/models/device_type.dart';
import 'package:yun_connect/models/transfer/transfer_models.dart';
import 'package:yun_connect/services/client/transfer_sender.dart';
import 'package:yun_connect/services/crypto/cert_service.dart';
import 'package:yun_connect/services/server/https_server.dart';
import 'package:yun_connect/services/server/transfer_receiver.dart';
import 'package:yun_connect/services/storage/android_file_bridge.dart';
import 'package:yun_connect/services/storage/key_value_store.dart';

class _InMemoryStore implements KeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

void main() {
  late DeviceIdentity receiverIdentity;
  late DeviceIdentity senderIdentity;

  setUpAll(() async {
    const certService = CertService();
    receiverIdentity = await certService.loadOrCreate(_InMemoryStore());
    senderIdentity = await certService.loadOrCreate(_InMemoryStore());
  });

  test('E2E HTTPS: gửi nhiều file + cấu trúc thư mục và xác minh byte + SHA-256',
      () async {
    final workDir = await Directory.systemTemp.createTemp('lan_share_e2e_');
    final srcDir = await Directory('${workDir.path}/src').create();
    final outDir = await Directory('${workDir.path}/out').create();
    final tmpDir = await Directory('${workDir.path}/tmp').create();

    addTearDown(() async {
      if (await workDir.exists()) {
        await workDir.delete(recursive: true);
      }
    });

    // Tạo 2 file mẫu: 1 file text nhỏ và 1 file nhị phân 256 KB nằm trong thư mục con.
    final file1 = File('${srcDir.path}/hello.txt');
    await file1.writeAsString('YunConnect privacy-first LAN transfer!');

    final file2 = File('${srcDir.path}/payload.bin');
    final binData = Uint8List.fromList(
      List<int>.generate(256 * 1024, (i) => (i * 31 + 17) & 0xFF),
    );
    await file2.writeAsBytes(binData);

    final receiverProgress = <TransferProgress>[];
    final storage = DirectoryFileStorage(outputDir: outDir, tempRootDir: tmpDir);
    final receiver = TransferReceiver(
      storage: storage,
      onIncomingRequest: (req) => req.respond(true),
      onProgress: receiverProgress.add,
    );

    final server = LanHttpsServer();
    late int boundPort;
    boundPort = await server.start(
      receiverIdentity,
      0,
      () => DeviceInfo(
        alias: 'Android Receiver',
        deviceType: DeviceType.mobile,
        fingerprint: receiverIdentity.fingerprint,
        port: boundPort,
        protocolVersion: AppConstants.protocolVersion,
      ),
      configureExtraRoutes: receiver.registerRoutes,
    );
    addTearDown(server.stop);

    final selfInfo = DeviceInfo(
      alias: 'Android Sender',
      deviceType: DeviceType.mobile,
      fingerprint: senderIdentity.fingerprint,
      port: 53318,
      protocolVersion: AppConstants.protocolVersion,
    );
    final targetInfo = DeviceInfo(
      alias: 'Android Receiver',
      deviceType: DeviceType.mobile,
      fingerprint: receiverIdentity.fingerprint,
      port: boundPort,
      protocolVersion: AppConstants.protocolVersion,
      ip: '127.0.0.1',
    );

    final items = [
      PendingSendItem(
        localPath: file1.path,
        metadata: TransferItemMetadata(
          id: 'f1',
          fileName: 'hello.txt',
          relativePath: 'Docs/hello.txt',
          size: await file1.length(),
          mimeType: 'text/plain',
        ),
      ),
      PendingSendItem(
        localPath: file2.path,
        metadata: TransferItemMetadata(
          id: 'f2',
          fileName: 'payload.bin',
          relativePath: 'Docs/Sub/payload.bin',
          size: await file2.length(),
          mimeType: 'application/octet-stream',
        ),
      ),
    ];

    final sender = TransferSender();
    final senderProgress = <TransferProgress>[];
    final result = await sender.send(
      selfInfo: selfInfo,
      target: targetInfo,
      items: items,
      onProgress: senderProgress.add,
    );

    expect(result.status, equals(TransferStatus.completed));
    expect(result.completedFiles, equals(2));
    expect(receiverProgress.last.status, equals(TransferStatus.completed));
    expect(receiverProgress.last.savedPaths.length, equals(2));

    final saved1 = File('${outDir.path}/Docs/hello.txt');
    final saved2 = File('${outDir.path}/Docs/Sub/payload.bin');
    expect(await saved1.exists(), isTrue);
    expect(await saved2.exists(), isTrue);
    expect(await saved1.readAsString(), equals('YunConnect privacy-first LAN transfer!'));
    expect(await saved2.readAsBytes(), equals(binData));
  });

  test('E2E HTTPS: gửi đoạn text UTF-8 nhận trực tiếp trong receivedTexts',
      () async {
    final workDir = await Directory.systemTemp.createTemp('lan_share_txt_');
    final outDir = await Directory('${workDir.path}/out').create();
    final tmpDir = await Directory('${workDir.path}/tmp').create();
    addTearDown(() async {
      if (await workDir.exists()) {
        await workDir.delete(recursive: true);
      }
    });

    final receiverProgress = <TransferProgress>[];
    final receiver = TransferReceiver(
      storage: DirectoryFileStorage(outputDir: outDir, tempRootDir: tmpDir),
      onIncomingRequest: (req) {
        expect(req.isTextOnly, isTrue);
        req.respond(true);
      },
      onProgress: receiverProgress.add,
    );

    final server = LanHttpsServer();
    late int boundPort;
    boundPort = await server.start(
      receiverIdentity,
      0,
      () => DeviceInfo(
        alias: 'Receiver',
        deviceType: DeviceType.mobile,
        fingerprint: receiverIdentity.fingerprint,
        port: boundPort,
        protocolVersion: AppConstants.protocolVersion,
      ),
      configureExtraRoutes: receiver.registerRoutes,
    );
    addTearDown(server.stop);

    const message = 'Xin chào YunConnect — truyền văn bản nội bộ hoàn toàn bảo mật!';
    final msgBytes = utf8.encode(message);

    final sender = TransferSender();
    final result = await sender.send(
      selfInfo: DeviceInfo(
        alias: 'Sender',
        deviceType: DeviceType.mobile,
        fingerprint: senderIdentity.fingerprint,
        port: 53318,
        protocolVersion: AppConstants.protocolVersion,
      ),
      target: DeviceInfo(
        alias: 'Receiver',
        deviceType: DeviceType.mobile,
        fingerprint: receiverIdentity.fingerprint,
        port: boundPort,
        protocolVersion: AppConstants.protocolVersion,
        ip: '127.0.0.1',
      ),
      items: [
        PendingSendItem(
          textContent: message,
          metadata: TransferItemMetadata(
            id: 't1',
            fileName: 'text.txt',
            relativePath: 'text.txt',
            size: msgBytes.length,
            mimeType: 'text/plain',
            isText: true,
            preview: message,
          ),
        ),
      ],
      onProgress: (_) {},
    );

    expect(result.status, equals(TransferStatus.completed));
    expect(receiverProgress.last.status, equals(TransferStatus.completed));
    expect(receiverProgress.last.receivedTexts, equals([message]));
    expect(receiverProgress.last.savedPaths, isEmpty);
  });

  test('E2E HTTPS: người nhận từ chối thì ném TransferDeclinedException và không ghi file',
      () async {
    final workDir = await Directory.systemTemp.createTemp('lan_share_decline_');
    final outDir = await Directory('${workDir.path}/out').create();
    final tmpDir = await Directory('${workDir.path}/tmp').create();
    addTearDown(() async {
      if (await workDir.exists()) {
        await workDir.delete(recursive: true);
      }
    });

    final receiver = TransferReceiver(
      storage: DirectoryFileStorage(outputDir: outDir, tempRootDir: tmpDir),
      onIncomingRequest: (req) => req.respond(false),
    );

    final server = LanHttpsServer();
    late int boundPort;
    boundPort = await server.start(
      receiverIdentity,
      0,
      () => DeviceInfo(
        alias: 'Receiver',
        deviceType: DeviceType.mobile,
        fingerprint: receiverIdentity.fingerprint,
        port: boundPort,
        protocolVersion: AppConstants.protocolVersion,
      ),
      configureExtraRoutes: receiver.registerRoutes,
    );
    addTearDown(server.stop);

    final sender = TransferSender();
    await expectLater(
      sender.send(
        selfInfo: DeviceInfo(
          alias: 'Sender',
          deviceType: DeviceType.mobile,
          fingerprint: senderIdentity.fingerprint,
          port: 53318,
          protocolVersion: AppConstants.protocolVersion,
        ),
        target: DeviceInfo(
          alias: 'Receiver',
          deviceType: DeviceType.mobile,
          fingerprint: receiverIdentity.fingerprint,
          port: boundPort,
          protocolVersion: AppConstants.protocolVersion,
          ip: '127.0.0.1',
        ),
        items: [
          PendingSendItem(
            textContent: 'secret',
            metadata: const TransferItemMetadata(
              id: 't1',
              fileName: 'text.txt',
              relativePath: 'text.txt',
              size: 6,
              mimeType: 'text/plain',
              isText: true,
              preview: 'secret',
            ),
          ),
        ],
        onProgress: (_) {},
      ),
      throwsA(isA<TransferDeclinedException>()),
    );

    expect(outDir.listSync(), isEmpty);
  });

  test('Bảo mật: token sai bị từ chối 403 và SHA-256 sai bị từ chối 400',
      () async {
    final workDir = await Directory.systemTemp.createTemp('lan_share_sec_');
    final outDir = await Directory('${workDir.path}/out').create();
    final tmpDir = await Directory('${workDir.path}/tmp').create();
    addTearDown(() async {
      if (await workDir.exists()) {
        await workDir.delete(recursive: true);
      }
    });

    final receiver = TransferReceiver(
      storage: DirectoryFileStorage(outputDir: outDir, tempRootDir: tmpDir),
      onIncomingRequest: (req) => req.respond(true),
    );

    final server = LanHttpsServer();
    late int boundPort;
    boundPort = await server.start(
      receiverIdentity,
      0,
      () => DeviceInfo(
        alias: 'Receiver',
        deviceType: DeviceType.mobile,
        fingerprint: receiverIdentity.fingerprint,
        port: boundPort,
        protocolVersion: AppConstants.protocolVersion,
      ),
      configureExtraRoutes: receiver.registerRoutes,
    );
    addTearDown(server.stop);

    final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..badCertificateCallback = (_, _, _) => true;
    addTearDown(() => client.close(force: true));

    // 1. Gửi prepare-upload để lấy sessionId & token thật
    final prepReq = await client.postUrl(
      Uri.parse('https://127.0.0.1:$boundPort${AppConstants.apiPrefix}/prepare-upload'),
    );
    prepReq.headers.contentType = ContentType.json;
    prepReq.write(
      jsonEncode(
        PrepareUploadRequest(
          info: DeviceInfo(
            alias: 'Attacker',
            deviceType: DeviceType.mobile,
            fingerprint: senderIdentity.fingerprint,
            port: 53318,
            protocolVersion: AppConstants.protocolVersion,
          ),
          files: const {
            'f1': TransferItemMetadata(
              id: 'f1',
              fileName: 'a.txt',
              relativePath: 'a.txt',
              size: 4,
              mimeType: 'text/plain',
            ),
          },
        ).toJson(),
      ),
    );
    final prepResp = await prepReq.close();
    final prepJson = jsonDecode(await utf8.decodeStream(prepResp)) as Map<String, dynamic>;
    final sessionId = prepJson['sessionId'] as String;
    final validToken = (prepJson['files'] as Map<String, dynamic>)['f1'] as String;

    // 2. Upload với token giả -> 403
    final badTokenReq = await client.postUrl(
      Uri.parse(
        'https://127.0.0.1:$boundPort${AppConstants.apiPrefix}/upload?sessionId=$sessionId&fileId=f1&token=deadbeef',
      ),
    );
    badTokenReq.add(utf8.encode('1234'));
    final badTokenResp = await badTokenReq.close();
    await badTokenResp.drain<void>();
    expect(badTokenResp.statusCode, equals(HttpStatus.forbidden));

    // 3. Upload với token thật nhưng SHA-256 sai -> 400 và không lưu file
    final badHashReq = await client.postUrl(
      Uri.parse(
        'https://127.0.0.1:$boundPort${AppConstants.apiPrefix}/upload?sessionId=$sessionId&fileId=f1&token=$validToken',
      ),
    );
    badHashReq.headers.set('x-yunconnect-sha256', '0' * 64);
    badHashReq.add(utf8.encode('1234'));
    final badHashResp = await badHashReq.close();
    await badHashResp.drain<void>();
    expect(badHashResp.statusCode, equals(HttpStatus.badRequest));
    expect(outDir.listSync(), isEmpty);
  });

  test('E2E HTTPS song song: gửi 6 tệp cùng lúc với Keep-Alive và kiểm tra đủ byte',
      () async {
    final workDir = await Directory.systemTemp.createTemp('lan_share_par_');
    final srcDir = await Directory('${workDir.path}/src').create();
    final outDir = await Directory('${workDir.path}/out').create();
    final tmpDir = await Directory('${workDir.path}/tmp').create();
    addTearDown(() async {
      if (await workDir.exists()) {
        await workDir.delete(recursive: true);
      }
    });

    final items = <PendingSendItem>[];
    final expectedBytes = <String, List<int>>{};
    for (var i = 0; i < 6; i++) {
      final data = List<int>.generate(128 * 1024 + i * 137, (k) => (k + i) & 0xFF);
      final f = File('${srcDir.path}/chunk_$i.bin');
      await f.writeAsBytes(data);
      expectedBytes['Batch/chunk_$i.bin'] = data;
      items.add(
        PendingSendItem(
          localPath: f.path,
          metadata: TransferItemMetadata(
            id: 'p$i',
            fileName: 'chunk_$i.bin',
            relativePath: 'Batch/chunk_$i.bin',
            size: data.length,
            mimeType: 'application/octet-stream',
          ),
        ),
      );
    }

    final receiverProgress = <TransferProgress>[];
    final receiver = TransferReceiver(
      storage: DirectoryFileStorage(outputDir: outDir, tempRootDir: tmpDir),
      onIncomingRequest: (req) => req.respond(true),
      onProgress: receiverProgress.add,
    );

    final server = LanHttpsServer();
    late int boundPort;
    boundPort = await server.start(
      receiverIdentity,
      0,
      () => DeviceInfo(
        alias: 'Receiver',
        deviceType: DeviceType.mobile,
        fingerprint: receiverIdentity.fingerprint,
        port: boundPort,
        protocolVersion: AppConstants.protocolVersion,
      ),
      configureExtraRoutes: receiver.registerRoutes,
    );
    addTearDown(server.stop);

    final sender = TransferSender();
    final result = await sender.send(
      selfInfo: DeviceInfo(
        alias: 'Sender',
        deviceType: DeviceType.mobile,
        fingerprint: senderIdentity.fingerprint,
        port: 53318,
        protocolVersion: AppConstants.protocolVersion,
      ),
      target: DeviceInfo(
        alias: 'Receiver',
        deviceType: DeviceType.mobile,
        fingerprint: receiverIdentity.fingerprint,
        port: boundPort,
        protocolVersion: AppConstants.protocolVersion,
        ip: '127.0.0.1',
      ),
      items: items,
      onProgress: (_) {},
    );

    expect(result.status, equals(TransferStatus.completed));
    expect(result.completedFiles, equals(6));
    expect(receiverProgress.last.status, equals(TransferStatus.completed));
    for (final entry in expectedBytes.entries) {
      final saved = File('${outDir.path}/${entry.key}');
      expect(await saved.exists(), isTrue);
      expect(await saved.readAsBytes(), equals(entry.value));
    }
  });
}
