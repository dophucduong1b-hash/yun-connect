import 'transfer_models.dart';

/// Bản ghi lịch sử một phiên truyền file/thư mục/văn bản/liên kết lưu cục bộ trên máy.
class TransferHistoryEntry {
  final String id;
  final DateTime timestamp;
  final TransferDirection direction;
  final String peerAlias;
  final String peerShortCode;
  final TransferStatus status;
  final int itemCount;
  final int totalBytes;
  final List<String> fileNames;
  final String? textContent;
  final List<String> savedPaths;

  const TransferHistoryEntry({
    required this.id,
    required this.timestamp,
    required this.direction,
    required this.peerAlias,
    required this.peerShortCode,
    required this.status,
    required this.itemCount,
    required this.totalBytes,
    this.fileNames = const [],
    this.textContent,
    this.savedPaths = const [],
  });

  bool get isText => textContent != null && textContent!.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.millisecondsSinceEpoch,
        'direction': direction.name,
        'peerAlias': peerAlias,
        'peerShortCode': peerShortCode,
        'status': status.name,
        'itemCount': itemCount,
        'totalBytes': totalBytes,
        'fileNames': fileNames,
        if (textContent != null) 'textContent': textContent,
        'savedPaths': savedPaths,
      };

  factory TransferHistoryEntry.fromJson(Map<String, dynamic> json) {
    final dirName = json['direction'] as String? ?? 'receive';
    final statusName = json['status'] as String? ?? 'completed';
    return TransferHistoryEntry(
      id: json['id'] as String? ?? '',
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (json['timestamp'] as num?)?.toInt() ?? 0,
      ),
      direction: TransferDirection.values.firstWhere(
        (e) => e.name == dirName,
        orElse: () => TransferDirection.receive,
      ),
      peerAlias: json['peerAlias'] as String? ?? '',
      peerShortCode: json['peerShortCode'] as String? ?? '',
      status: TransferStatus.values.firstWhere(
        (e) => e.name == statusName,
        orElse: () => TransferStatus.completed,
      ),
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      fileNames: (json['fileNames'] as List?)
              ?.whereType<String>()
              .toList(growable: false) ??
          const [],
      textContent: json['textContent'] as String?,
      savedPaths: (json['savedPaths'] as List?)
              ?.whereType<String>()
              .toList(growable: false) ??
          const [],
    );
  }
}
