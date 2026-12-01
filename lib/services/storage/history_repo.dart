import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/transfer/transfer_history.dart';

/// Lưu trữ lịch sử truyền tệp cục bộ bằng SharedPreferences (100% offline, tối đa 200 mục).
class HistoryRepo {
  static const String _key = 'yunconnect_transfer_history_v1';
  static const int maxEntries = 200;

  final SharedPreferences _prefs;

  HistoryRepo(this._prefs);

  static Future<HistoryRepo> create() async {
    final prefs = await SharedPreferences.getInstance();
    return HistoryRepo(prefs);
  }

  List<TransferHistoryEntry> load() {
    final raw = _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(TransferHistoryEntry.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<List<TransferHistoryEntry>> add(TransferHistoryEntry entry) async {
    final list = <TransferHistoryEntry>[entry, ...load()];
    if (list.length > maxEntries) {
      list.removeRange(maxEntries, list.length);
    }
    await _save(list);
    return list;
  }

  Future<List<TransferHistoryEntry>> remove(String id) async {
    final list = load().where((e) => e.id != id).toList(growable: false);
    await _save(list);
    return list;
  }

  Future<void> clear() async {
    await _prefs.remove(_key);
  }

  Future<void> _save(List<TransferHistoryEntry> list) async {
    final encoded = jsonEncode(list.map((e) => e.toJson()).toList());
    await _prefs.setString(_key, encoded);
  }
}
