import '../../core/errors.dart';
import '../../core/path_sanitizer.dart';
import '../device_info.dart';

/// Metadata của một mục (file hoặc đoạn text) trong phiên truyền qua LAN.
class TransferItemMetadata {
  final String id;
  final String fileName;
  final String relativePath;
  final int size;
  final String mimeType;
  final bool isText;
  final String? preview;

  const TransferItemMetadata({
    required this.id,
    required this.fileName,
    required this.relativePath,
    required this.size,
    required this.mimeType,
    this.isText = false,
    this.preview,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fileName': fileName,
      'relativePath': relativePath,
      'size': size,
      'mimeType': mimeType,
      'isText': isText,
      if (preview != null) 'preview': preview,
    };
  }

  factory TransferItemMetadata.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final rawName = json['fileName'];
    final size = json['size'];
    if (id is! String || id.isEmpty) {
      throw const ProtocolException('Thiếu trường id của mục truyền.');
    }
    if (rawName is! String || rawName.isEmpty) {
      throw const ProtocolException('Thiếu trường fileName.');
    }
    if (size is! int || size < 0) {
      throw const ProtocolException('Trường size không hợp lệ.');
    }

    final safeName = PathSanitizer.sanitizeFileName(rawName);
    final rawRel = json['relativePath'] is String
        ? json['relativePath'] as String
        : safeName;
    final safeRel = PathSanitizer.sanitizeRelativePath(
      rawRel,
      fallbackFileName: safeName,
    );

    final mime = json['mimeType'] is String && (json['mimeType'] as String).isNotEmpty
        ? json['mimeType'] as String
        : 'application/octet-stream';
    final isText = json['isText'] == true;
    final rawPreview = json['preview'] is String ? json['preview'] as String : null;
    final preview = rawPreview != null && rawPreview.length > 300
        ? '${rawPreview.substring(0, 300)}…'
        : rawPreview;

    return TransferItemMetadata(
      id: id,
      fileName: safeName,
      relativePath: safeRel,
      size: size,
      mimeType: mime,
      isText: isText,
      preview: preview,
    );
  }
}

/// Một mục đang chờ gửi trong hàng đợi phía người gửi (file thực trên máy hoặc đoạn text).
class PendingSendItem {
  final TransferItemMetadata metadata;
  final String? localPath;
  final String? textContent;

  const PendingSendItem({
    required this.metadata,
    this.localPath,
    this.textContent,
  }) : assert(
          (localPath != null && textContent == null) ||
              (localPath == null && textContent != null),
          'Mỗi mục gửi phải có đúng một nguồn: localPath hoặc textContent.',
        );

  bool get isText => metadata.isText && textContent != null;
}

/// Payload gửi tới POST /api/v1/prepare-upload.
class PrepareUploadRequest {
  final DeviceInfo info;
  final Map<String, TransferItemMetadata> files;

  const PrepareUploadRequest({
    required this.info,
    required this.files,
  });

  int get totalBytes =>
      files.values.fold<int>(0, (sum, item) => sum + item.size);

  Map<String, dynamic> toJson() {
    return {
      'info': info.toJson(),
      'files': {
        for (final entry in files.entries) entry.key: entry.value.toJson(),
      },
    };
  }

  factory PrepareUploadRequest.fromJson(
    Map<String, dynamic> json, {
    String? senderIp,
    int maxFiles = 5000,
  }) {
    final infoJson = json['info'];
    final filesJson = json['files'];
    if (infoJson is! Map<String, dynamic>) {
      throw const ProtocolException('Thiếu thông tin thiết bị gửi (info).');
    }
    if (filesJson is! Map<String, dynamic> || filesJson.isEmpty) {
      throw const ProtocolException('Danh sách file (files) trống hoặc không hợp lệ.');
    }
    if (filesJson.length > maxFiles) {
      throw ProtocolException('Vượt quá số lượng tối đa $maxFiles mục mỗi phiên.');
    }

    final info = DeviceInfo.fromJson(infoJson, ip: senderIp);
    final parsedFiles = <String, TransferItemMetadata>{};
    for (final entry in filesJson.entries) {
      final raw = entry.value;
      if (raw is! Map<String, dynamic>) {
        throw const ProtocolException('Metadata file không đúng định dạng object.');
      }
      final item = TransferItemMetadata.fromJson(raw);
      parsedFiles[item.id] = item;
    }

    return PrepareUploadRequest(info: info, files: parsedFiles);
  }
}

/// Phản hồi từ POST /api/v1/prepare-upload khi người nhận chấp nhận.
class PrepareUploadResponse {
  final String sessionId;
  final Map<String, String> files;

  const PrepareUploadResponse({
    required this.sessionId,
    required this.files,
  });

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'files': files,
      };

  factory PrepareUploadResponse.fromJson(Map<String, dynamic> json) {
    final sessionId = json['sessionId'];
    final filesRaw = json['files'];
    if (sessionId is! String || sessionId.isEmpty) {
      throw const ProtocolException('Phản hồi thiếu sessionId.');
    }
    if (filesRaw is! Map<String, dynamic>) {
      throw const ProtocolException('Phản hồi thiếu bảng token files.');
    }
    final tokens = <String, String>{};
    for (final entry in filesRaw.entries) {
      if (entry.value is! String || (entry.value as String).isEmpty) {
        throw const ProtocolException('Token file không hợp lệ.');
      }
      tokens[entry.key] = entry.value as String;
    }
    return PrepareUploadResponse(sessionId: sessionId, files: tokens);
  }
}

enum TransferDirection { send, receive }

enum TransferStatus {
  waitingApproval,
  transferring,
  completed,
  declined,
  cancelled,
  failed,
}

/// Trạng thái tiến độ theo thời gian thực của một phiên gửi hoặc nhận.
class TransferProgress {
  final String sessionId;
  final TransferDirection direction;
  final DeviceInfo peer;
  final TransferStatus status;
  final List<TransferItemMetadata> items;
  final String? currentFileName;
  final int completedFiles;
  final int totalFiles;
  final int transferredBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final String? errorMessage;
  final List<String> receivedTexts;
  final List<String> savedPaths;

  const TransferProgress({
    required this.sessionId,
    required this.direction,
    required this.peer,
    required this.status,
    required this.items,
    this.currentFileName,
    this.completedFiles = 0,
    required this.totalFiles,
    this.transferredBytes = 0,
    required this.totalBytes,
    this.bytesPerSecond = 0,
    this.errorMessage,
    this.receivedTexts = const [],
    this.savedPaths = const [],
  });

  double get fraction {
    if (status == TransferStatus.completed) return 1.0;
    if (totalBytes <= 0) {
      return totalFiles > 0 ? (completedFiles / totalFiles).clamp(0.0, 1.0) : 0.0;
    }
    return (transferredBytes / totalBytes).clamp(0.0, 1.0);
  }

  bool get isFinished =>
      status == TransferStatus.completed ||
      status == TransferStatus.declined ||
      status == TransferStatus.cancelled ||
      status == TransferStatus.failed;

  TransferProgress copyWith({
    String? sessionId,
    TransferStatus? status,
    String? currentFileName,
    int? completedFiles,
    int? transferredBytes,
    double? bytesPerSecond,
    String? errorMessage,
    List<String>? receivedTexts,
    List<String>? savedPaths,
  }) {
    return TransferProgress(
      sessionId: sessionId ?? this.sessionId,
      direction: direction,
      peer: peer,
      status: status ?? this.status,
      items: items,
      currentFileName: currentFileName ?? this.currentFileName,
      completedFiles: completedFiles ?? this.completedFiles,
      totalFiles: totalFiles,
      transferredBytes: transferredBytes ?? this.transferredBytes,
      totalBytes: totalBytes,
      bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
      errorMessage: errorMessage ?? this.errorMessage,
      receivedTexts: receivedTexts ?? this.receivedTexts,
      savedPaths: savedPaths ?? this.savedPaths,
    );
  }
}

/// Nguồn phiên truyền đến (YunConnect LAN, Android Quick Share, hoặc Web Drop).
enum IncomingTransferSource { yunzy, quickshare, webdrop }

/// Yêu cầu nhận file đến chờ người dùng xác nhận Chấp nhận / Từ chối.
class IncomingTransferRequest {
  final String requestId;
  final DeviceInfo sender;
  final List<TransferItemMetadata> items;
  final int totalBytes;
  final IncomingTransferSource source;
  final String? pinCode;
  final void Function(bool accepted) respond;

  const IncomingTransferRequest({
    required this.requestId,
    required this.sender,
    required this.items,
    required this.totalBytes,
    this.source = IncomingTransferSource.yunzy,
    this.pinCode,
    required this.respond,
  });

  bool get isTextOnly => items.isNotEmpty && items.every((item) => item.isText);
}
