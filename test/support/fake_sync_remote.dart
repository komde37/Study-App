import 'dart:io';

import 'package:study_planner/data/sync/sync_engine.dart';

/// 메모리 안의 가짜 서버. 실제 Supabase 표와 같은 규칙으로 움직여요.
///
/// - 같은 키의 줄은 올린 updated_at이 같거나 늦을 때만 바꿔요(서버 트리거와 같아요).
/// - 받은 줄마다 서버 시각(synced_us)과 순번(seq)을 매기고, 그 순서로 내줘요.
class FakeSyncRemote implements SyncRemote {
  final Map<String, Map<String, Map<String, Object?>>> tables = {};

  /// 서버 시계(마이크로초). 줄을 받을 때마다 조금씩 가요.
  int nowUs = 1700000000000000;
  int _seq = 0;

  /// true면 인터넷이 끊긴 것처럼 실패해요.
  bool offline = false;

  int upsertCalls = 0;

  static String _keyColumn(String table) => table == 'settings' ? 'key' : 'id';

  Map<String, Map<String, Object?>> _table(String name) => tables.putIfAbsent(name, () => {});

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows) async {
    if (offline) throw const SocketException('offline');
    upsertCalls++;
    final t = _table(table);
    for (final r in rows) {
      final key = r[_keyColumn(table)]! as String;
      final old = t[key];
      if (old != null && (r['updated_at']! as int) < (old['updated_at']! as int)) continue;
      nowUs += 1000;
      t[key] = {...?old, ...r, 'synced_us': nowUs, 'seq': ++_seq};
    }
  }

  /// 서버에서 늦게 끝난 저장처럼, 이미 지나간 서버 시각으로 줄을 넣어요.
  void putLate(String table, Map<String, Object?> row, {required int syncedUs}) {
    _table(table)[row[_keyColumn(table)]! as String] = {...row, 'synced_us': syncedUs, 'seq': ++_seq};
  }

  @override
  Future<List<Map<String, Object?>>> pull(
    String table, {
    required int afterUs,
    required int afterSeq,
    required int limit,
  }) async {
    if (offline) throw const SocketException('offline');
    final rows =
        _table(table).values.where((r) {
          final us = r['synced_us']! as int, seq = r['seq']! as int;
          return us > afterUs || (us == afterUs && seq > afterSeq);
        }).toList()..sort((a, b) {
          final c = (a['synced_us']! as int).compareTo(b['synced_us']! as int);
          return c != 0 ? c : (a['seq']! as int).compareTo(b['seq']! as int);
        });
    return [for (final r in rows.take(limit)) Map.of(r)];
  }

  Map<String, Object?>? row(String table, String key) => _table(table)[key];
}
