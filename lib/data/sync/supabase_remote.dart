import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_engine.dart';

/// [SyncRemote]의 실제 Supabase 쪽. 로그인한 사용자의 줄만 읽고 써요(서버 RLS도 같은 걸 막아요).
class SupabaseSyncRemote implements SyncRemote {
  SupabaseSyncRemote(this._client);

  final SupabaseClient _client;

  static const _conflict = {
    'subjects': 'user_id,id',
    'tasks': 'user_id,id',
    'study_sessions': 'user_id,id',
    'settings': 'user_id,key',
    'notes': 'user_id,id',
  };

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('로그인하지 않았어요');
    return user.id;
  }

  @override
  Future<void> upsert(String table, List<Map<String, Object?>> rows) async {
    if (rows.isEmpty) return;
    final userId = _userId;
    await _client
        .from(table)
        .upsert([for (final r in rows) {...r, 'user_id': userId}], onConflict: _conflict[table]);
  }

  @override
  Future<List<Map<String, Object?>>> pull(
    String table, {
    required int afterUs,
    required int afterSeq,
    required int limit,
  }) async {
    final rows = await _client
        .from(table)
        .select()
        .eq('user_id', _userId)
        .or('synced_us.gt.$afterUs,and(synced_us.eq.$afterUs,seq.gt.$afterSeq)')
        .order('synced_us', ascending: true)
        .order('seq', ascending: true)
        .limit(limit);
    return [for (final r in rows) Map<String, Object?>.from(r)];
  }
}
