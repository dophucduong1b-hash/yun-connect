import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/logger.dart';

/// Quản lý MulticastLock và WifiLock hiệu năng cao trên Android cho discovery và truyền file LAN.
class AndroidMulticastLock {
  static const MethodChannel _channel = MethodChannel('yun_connect/multicast');

  const AndroidMulticastLock._();

  static Future<void> acquire() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('acquire');
    } catch (e) {
      logDebug('Không bật được Android MulticastLock: $e');
    }
  }

  static Future<void> release() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('release');
    } catch (e) {
      logDebug('Không giải phóng được Android MulticastLock: $e');
    }
  }

  /// Bật WifiLock hiệu năng cao / độ trễ thấp trong lúc truyền file để tối đa băng thông LAN.
  static Future<void> acquireWifiLock() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('acquireWifiLock');
    } catch (e) {
      logDebug('Không bật được Android WifiLock: $e');
    }
  }

  /// Giải phóng WifiLock ngay khi phiên truyền kết thúc.
  static Future<void> releaseWifiLock() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('releaseWifiLock');
    } catch (e) {
      logDebug('Không giải phóng được Android WifiLock: $e');
    }
  }
}
