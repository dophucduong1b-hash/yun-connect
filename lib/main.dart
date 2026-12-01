import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/logger.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Chỉ bật log kỹ thuật ở chế độ debug; tuyệt đối không log tên file hay nội dung.
  AppLogger.enabled = kDebugMode;

  runApp(
    const ProviderScope(
      child: YunConnectApp(),
    ),
  );
}
