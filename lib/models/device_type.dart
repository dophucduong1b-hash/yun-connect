/// Phân loại thiết bị hiển thị trên giao diện và trong giao thức.
enum DeviceType {
  mobile,
  desktop,
  unknown;

  /// Parse an toàn từ chuỗi JSON; mọi giá trị lạ đều trả về [unknown].
  static DeviceType fromString(Object? value) {
    if (value is! String) return DeviceType.unknown;
    switch (value) {
      case 'mobile':
        return DeviceType.mobile;
      case 'desktop':
        return DeviceType.desktop;
      default:
        return DeviceType.unknown;
    }
  }

  String toJson() => name;
}
