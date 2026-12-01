import 'dart:io';

/// Tiện ích tra cứu địa chỉ IPv4 nội bộ (LAN) của thiết bị.
class NetworkInfoService {
  const NetworkInfoService();

  /// Trả về danh sách các địa chỉ IPv4 private (10/8, 172.16/12, 192.168/16),
  /// loại bỏ loopback (127.x.x.x) và link-local.
  Future<List<String>> localIPv4s() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false,
    );

    final result = <String>[];
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        final ip = addr.address;
        if (!addr.isLoopback && isPrivateIPv4(ip) && !result.contains(ip)) {
          result.add(ip);
        }
      }
    }
    return result;
  }

  /// Kiểm tra một chuỗi IPv4 có thuộc dải địa chỉ mạng nội bộ RFC1918 không.
  static bool isPrivateIPv4(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return false;
    final octets = <int>[];
    for (final part in parts) {
      final value = int.tryParse(part);
      if (value == null || value < 0 || value > 255) return false;
      octets.add(value);
    }

    // 10.0.0.0/8
    if (octets[0] == 10) return true;
    // 172.16.0.0/12
    if (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) return true;
    // 192.168.0.0/16
    if (octets[0] == 192 && octets[1] == 168) return true;

    return false;
  }
}
