import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yun_connect/core/path_sanitizer.dart';
import 'package:yun_connect/services/storage/android_file_bridge.dart';

void main() {
  test('sanitizeRelativePath chặn path traversal và ký tự nguy hiểm', () {
    expect(
      PathSanitizer.sanitizeRelativePath(
        '../../etc/passwd',
        fallbackFileName: 'safe.txt',
      ),
      equals('etc/passwd'),
    );
    expect(
      PathSanitizer.sanitizeRelativePath(
        r'C:\Users\..\..\secret\doc?.pdf',
        fallbackFileName: 'safe.pdf',
      ),
      equals('Users/secret/doc_.pdf'),
    );
    expect(
      PathSanitizer.sanitizeRelativePath(
        '../..',
        fallbackFileName: 'fallback.bin',
      ),
      equals('fallback.bin'),
    );
    expect(
      PathSanitizer.sanitizeFileName('...hidden\x00name*.txt'),
      equals('hidden_name_.txt'),
    );
  });

  test('uniqueFileInDirectory tạo tên không ghi đè khi trùng file', () async {
    final tmp = await Directory.systemTemp.createTemp('yun_connect_path_test_');
    addTearDown(() async {
      if (await tmp.exists()) {
        await tmp.delete(recursive: true);
      }
    });

    final f1 = await PathSanitizer.uniqueFileInDirectory(tmp, 'Album/photo.jpg');
    await f1.writeAsString('first');

    final f2 = await PathSanitizer.uniqueFileInDirectory(tmp, 'Album/photo.jpg');
    expect(f2.path, endsWith('photo (1).jpg'));
    await f2.writeAsString('second');

    final f3 = await PathSanitizer.uniqueFileInDirectory(tmp, 'Album/photo.jpg');
    expect(f3.path, endsWith('photo (2).jpg'));
  });

  test('formatBytes hiển thị đơn vị chính xác', () {
    expect(PathSanitizer.formatBytes(0), equals('0 B'));
    expect(PathSanitizer.formatBytes(512), equals('512 B'));
    expect(PathSanitizer.formatBytes(1536), equals('1.50 KB'));
    expect(PathSanitizer.formatBytes(15 * 1024 * 1024), equals('15.0 MB'));
  });

  test('collectFolderItems duyệt đệ quy thư mục desktop và bỏ file rác hệ thống',
      () async {
    final tmp = await Directory.systemTemp.createTemp('yun_connect_folder_');
    addTearDown(() async {
      if (await tmp.exists()) {
        await tmp.delete(recursive: true);
      }
    });

    final root = await Directory('${tmp.path}/ProjectDocs').create();
    final sub = await Directory('${root.path}/Sub').create();
    await File('${root.path}/readme.txt').writeAsString('hi');
    await File('${sub.path}/report.pdf').writeAsBytes([1, 2, 3, 4]);
    await File('${root.path}/.DS_Store').writeAsString('junk');
    await File('${sub.path}/Thumbs.db').writeAsString('junk');

    final items = await AndroidFileBridge.collectFolderItems(root);
    final paths = items.map((e) => e.metadata.relativePath).toList()..sort();

    expect(paths, equals(['ProjectDocs/Sub/report.pdf', 'ProjectDocs/readme.txt']));
    expect(
      items.firstWhere((e) => e.metadata.fileName == 'report.pdf').metadata.mimeType,
      equals('application/pdf'),
    );
  });
}
