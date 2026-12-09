import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../domain/models.dart' show TaskState;
import '../db/database.dart';
import 'sync_keys.dart';

/// 서버 쪽. 실제는 Supabase([SupabaseSyncRemote]), 테스트는 메모리 가짜예요.
///
/// 줄은 서버 표의 열 이름을 쓰는 지도(Map)예요. 계정 구분(user_id)은 서버 쪽이 붙여요.
abstract interface class SyncRemote {
  /// 줄을 올려요. 같은 키의 줄이 서버에 있으면, 올린 줄의 updated_at이 같거나 늦을 때만 바뀌어요.
  Future<void> upsert(String table, List<Map<String, Object?>> rows);

  /// 서버가 받은 순서(synced_us, seq)로 ([afterUs], [afterSeq]) 뒤의 줄을 최대 [limit]개 줘요.
  Future<List<Map<String, Object?>>> pull(
    String table, {
    required int afterUs,
    required int afterSeq,
    required int limit,
  });
}

class SyncResult {
  const SyncResult({required this.pushed, required this.pulled});

  /// 올린 줄 수(지움 표시 포함).
  final int pushed;

  /// 받아서 이 폰에 반영한 줄 수. 0보다 크면 화면을 다시 읽어요.
  final int pulled;
}

enum _Merge { applied, skipped, waitingForParent }

/// 이 폰의 공부 기록과 서버를 맞춰요(개발 준비서 "동기화 규칙").
///
/// 1. 이 폰에서 고친 줄(dirty)과 지움 표시를 올려요.
/// 2. 서버가 마지막으로 받은 시각에서 1분 앞부터 다시 받아요. 같은 줄을 두 번 받아도 결과는 같아요.
/// 3. 고친 시각(updated_at)이 늦은 쪽이 이겨요. 캘린더 일정 연결 같은 폰에만 있는 값은 그대로 둬요.
class SyncEngine {
  SyncEngine(this._db, this._remote, {DateTime Function()? clock, this.pageSize = 500, this.batchSize = 200})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final SyncRemote _remote;
  final DateTime Function() _clock;
  final int pageSize;
  final int batchSize;

  /// 받는 순서. 할 일과 타이머 기록이 과목을 가리켜서 과목을 먼저 받아요.
  static const tables = ['subjects', 'tasks', 'study_sessions', 'settings', 'notes'];

  /// 서버에서 늦게 끝난 저장을 놓치지 않도록 마지막으로 받은 시각보다 이만큼 앞부터 다시 받아요.
  static const overlapMicros = 60 * 1000 * 1000;

  Future<SyncResult> sync({required String userId}) async {
    await _prepareFor(userId);
    final pushed = await _push();
    final pulled = await _pull();
    await _setLocal(SyncKeys.last, _clock().toIso8601String());
    return SyncResult(pushed: pushed, pulled: pulled);
  }

  // 폰에만 두는 설정(sync.*)은 고친 시각과 올릴 것 표시를 남기지 않아요.
  Future<String?> _getLocal(String key) async =>
      (await (_db.select(_db.settings)..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<void> _setLocal(String key, String value) => _db
      .into(_db.settings)
      .insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value, dirty: const Value(false)));

  /// 처음 로그인했거나 다른 계정으로 바꿨으면, 받은 시각을 지우고 이 폰의 기록을 모두 다시 올려요.
  Future<void> _prepareFor(String userId) async {
    if (await _getLocal(SyncKeys.user) == userId) return;
    final now = _clock().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await (_db.delete(_db.settings)..where((t) => t.key.like('sync.cursor.%'))).go();
      // 1차에서 만든 줄은 고친 시각이 0이에요. 두 폰의 같은 설정이 둘 다 0이면 어느 쪽이 이길지 정할 수 없어서
      // 지금 시각을 줘요.
      for (final table in ['settings', 'subjects', 'tasks', 'study_sessions', 'notes']) {
        await _db.customUpdate(
          'UPDATE $table SET updated_at = ? WHERE updated_at = 0',
          variables: [Variable.withInt(now)],
          updates: {},
        );
        await _db.customUpdate('UPDATE $table SET dirty = 1', updates: {});
      }
      await _setLocal(SyncKeys.user, userId);
    });
  }

  // 올리기

  Future<int> _push() async {
    var count = 0;

    final subjects = await (_db.select(_db.subjects)..where((t) => t.dirty.equals(true))).get();
    await _upsert('subjects', [for (final r in subjects) _subjectRow(r)]);
    for (final r in subjects) {
      await (_db.update(_db.subjects)..where((t) => t.id.equals(r.id) & t.updatedAt.equals(r.updatedAt))).write(
        const SubjectsCompanion(dirty: Value(false)),
      );
    }
    count += subjects.length;

    final tasks = await (_db.select(_db.tasks)..where((t) => t.dirty.equals(true))).get();
    await _upsert('tasks', [for (final r in tasks) _taskRow(r)]);
    for (final r in tasks) {
      await (_db.update(_db.tasks)..where((t) => t.id.equals(r.id) & t.updatedAt.equals(r.updatedAt))).write(
        const TasksCompanion(dirty: Value(false)),
      );
    }
    count += tasks.length;

    // 재고 있는 기록은 멈춘 뒤에 올려요.
    final sessions = await (_db.select(
      _db.studySessions,
    )..where((t) => t.dirty.equals(true) & t.end.isNotNull())).get();
    await _upsert('study_sessions', [for (final r in sessions) _sessionRow(r)]);
    for (final r in sessions) {
      await (_db.update(_db.studySessions)..where((t) => t.id.equals(r.id) & t.updatedAt.equals(r.updatedAt))).write(
        const StudySessionsCompanion(dirty: Value(false)),
      );
    }
    count += sessions.length;

    final settings = (await (_db.select(
      _db.settings,
    )..where((t) => t.dirty.equals(true))).get()).where((r) => SyncKeys.isSyncedSetting(r.key)).toList();
    await _upsert('settings', [
      for (final r in settings) {'key': r.key, 'value': r.value, 'deleted': false, 'updated_at': r.updatedAt},
    ]);
    for (final r in settings) {
      await (_db.update(_db.settings)..where((t) => t.key.equals(r.key) & t.updatedAt.equals(r.updatedAt))).write(
        const SettingsCompanion(dirty: Value(false)),
      );
    }
    count += settings.length;

    final notes = await (_db.select(_db.notes)..where((t) => t.dirty.equals(true))).get();
    await _upsert('notes', [for (final r in notes) _noteRow(r)]);
    for (final r in notes) {
      await (_db.update(_db.notes)..where((t) => t.id.equals(r.id) & t.updatedAt.equals(r.updatedAt))).write(
        const NotesCompanion(dirty: Value(false)),
      );
    }
    count += notes.length;

    // 지움 표시는 내용을 비워서 올려요. 서버에도 지운 할 일의 제목이 남지 않아요.
    final tombs = await _db.select(_db.tombstones).get();
    await _upsert('tasks', [
      for (final t in tombs.where((t) => t.kind == 'tasks'))
        {
          'id': t.id,
          'subject_id': null,
          'title': null,
          'day': null,
          'start_ms': null,
          'done': null,
          'created_ms': null,
          'moved_from': null,
          'state': null,
          'deleted': true,
          'updated_at': t.updatedAt,
        },
    ]);
    await _upsert('study_sessions', [
      for (final t in tombs.where((t) => t.kind == 'study_sessions'))
        {
          'id': t.id,
          'subject_id': null,
          'task_id': null,
          'start_ms': null,
          'end_ms': null,
          'deleted': true,
          'updated_at': t.updatedAt,
        },
    ]);
    await _upsert('settings', [
      for (final t in tombs.where((t) => t.kind == 'settings' && SyncKeys.isSyncedSetting(t.id)))
        {'key': t.id, 'value': null, 'deleted': true, 'updated_at': t.updatedAt},
    ]);
    await _upsert('notes', [
      for (final t in tombs.where((t) => t.kind == 'notes'))
        {
          'id': t.id,
          'day': null,
          'kind': null,
          'body': null,
          'start_ms': null,
          'end_ms': null,
          'created_ms': null,
          'deleted': true,
          'updated_at': t.updatedAt,
        },
    ]);
    for (final t in tombs) {
      await (_db.delete(
        _db.tombstones,
      )..where((x) => x.kind.equals(t.kind) & x.id.equals(t.id) & x.updatedAt.equals(t.updatedAt))).go();
    }
    return count + tombs.length;
  }

  Future<void> _upsert(String table, List<Map<String, Object?>> rows) async {
    for (var i = 0; i < rows.length; i += batchSize) {
      await _remote.upsert(table, rows.sublist(i, i + batchSize > rows.length ? rows.length : i + batchSize));
    }
  }

  static Map<String, Object?> _subjectRow(SubjectRow r) => {
    'id': r.id,
    'name': r.name,
    'palette_index': r.paletteIndex,
    'daily_goal_minutes': r.dailyGoalMinutes,
    'sort_order': r.sortOrder,
    'archived': r.archived,
    'deleted': false,
    'updated_at': r.updatedAt,
  };

  // 캘린더 일정 연결(linked_event_*)은 폰마다 달라서 올리지 않아요.
  static Map<String, Object?> _taskRow(TaskRow r) => {
    'id': r.id,
    'subject_id': r.subjectId,
    'title': r.title,
    'day': r.day,
    'start_ms': r.start?.millisecondsSinceEpoch,
    'done': r.done,
    'created_ms': r.createdAt.millisecondsSinceEpoch,
    'moved_from': r.movedFrom,
    'state': r.state,
    'deleted': false,
    'updated_at': r.updatedAt,
  };

  static Map<String, Object?> _noteRow(NoteRow r) => {
    'id': r.id,
    'day': r.day,
    'kind': r.kind,
    'body': r.body,
    'start_ms': r.start?.millisecondsSinceEpoch,
    'end_ms': r.end?.millisecondsSinceEpoch,
    'created_ms': r.createdAt.millisecondsSinceEpoch,
    'deleted': false,
    'updated_at': r.updatedAt,
  };

  static Map<String, Object?> _sessionRow(SessionRow r) => {
    'id': r.uid,
    'subject_id': r.subjectId,
    'task_id': r.taskId,
    'start_ms': r.start.millisecondsSinceEpoch,
    'end_ms': r.end!.millisecondsSinceEpoch,
    'deleted': false,
    'updated_at': r.updatedAt,
  };

  // 받기

  Future<int> _pull() async {
    var applied = 0;
    for (final table in tables) {
      final saved = int.tryParse(await _getLocal(SyncKeys.cursor(table)) ?? '') ?? 0;
      var afterUs = saved > overlapMicros ? saved - overlapMicros : 0;
      var afterSeq = -1;
      var maxUs = saved;
      var complete = true;
      while (true) {
        final page = await _remote.pull(table, afterUs: afterUs, afterSeq: afterSeq, limit: pageSize);
        var newestEdit = 0;
        await _db.transaction(() async {
          for (final row in page) {
            switch (await _merge(table, row)) {
              case _Merge.applied:
                applied++;
              case _Merge.waitingForParent:
                complete = false;
              case _Merge.skipped:
                break;
            }
            final us = _int(row['synced_us']);
            if (us > maxUs) maxUs = us;
            afterUs = us;
            afterSeq = _int(row['seq']);
            final edited = _int(row['updated_at']);
            if (edited > newestEdit) newestEdit = edited;
          }
          await _raiseClock(newestEdit);
        });
        if (page.length < pageSize) break;
      }
      // 과목이 아직 안 온 할 일이 있었으면 받은 시각을 앞으로 옮기지 않아서, 다음에 다시 받아요.
      if (complete) await _setLocal(SyncKeys.cursor(table), '$maxUs');
    }
    return applied;
  }

  /// 받은 줄 중 가장 늦은 고친 시각을 기억해요. 이 폰에서 다음에 고치면 이보다 늦은 시각을 써요.
  Future<void> _raiseClock(int edited) async {
    final floor = int.tryParse(await _getLocal(SyncKeys.clock) ?? '') ?? 0;
    if (edited > floor) await _setLocal(SyncKeys.clock, '$edited');
  }

  Future<_Merge> _merge(String table, Map<String, Object?> row) async {
    try {
      return switch (table) {
        'subjects' => await _mergeSubject(row),
        'tasks' => await _mergeTask(row),
        'study_sessions' => await _mergeSession(row),
        'settings' => await _mergeSetting(row),
        'notes' => await _mergeNote(row),
        _ => _Merge.skipped,
      };
    } on InvalidDataException catch (e) {
      // 서버 표의 check가 같은 값을 막아서 오지 않지만, 혹시 오면 그 줄만 건너뛰어요.
      debugPrint('동기화: $table 줄을 건너뛰어요 ($e)');
      return _Merge.skipped;
    }
  }

  /// 분류가 없는 줄(null)은 기다릴 부모가 없어서 true예요.
  Future<bool> _hasSubject(Object? id) async =>
      id == null ||
      id is String && await (_db.select(_db.subjects)..where((t) => t.id.equals(id))).getSingleOrNull() != null;

  /// 이 폰이 더 늦게 지웠으면 true.
  Future<bool> _deletedLaterHere(String kind, String id, int remoteAt) async {
    final tomb = await (_db.select(
      _db.tombstones,
    )..where((t) => t.kind.equals(kind) & t.id.equals(id))).getSingleOrNull();
    return tomb != null && tomb.updatedAt >= remoteAt;
  }

  Future<void> _forgetTombstone(String kind, String id) =>
      (_db.delete(_db.tombstones)..where((t) => t.kind.equals(kind) & t.id.equals(id))).go();

  Future<_Merge> _mergeSubject(Map<String, Object?> r) async {
    final id = r['id']! as String;
    final remoteAt = _int(r['updated_at']);
    final local = await (_db.select(_db.subjects)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (local != null && local.updatedAt >= remoteAt) return _Merge.skipped;
    if (r['deleted'] == true) {
      // 과목은 지우지 않고 숨겨요. 지움 표시가 와도 숨기기만 해요.
      if (local == null) return _Merge.skipped;
      await (_db.update(_db.subjects)..where((t) => t.id.equals(id))).write(
        SubjectsCompanion(archived: const Value(true), updatedAt: Value(remoteAt), dirty: const Value(false)),
      );
      return _Merge.applied;
    }
    await _db
        .into(_db.subjects)
        .insertOnConflictUpdate(
          SubjectsCompanion.insert(
            id: id,
            name: r['name']! as String,
            paletteIndex: _int(r['palette_index']),
            dailyGoalMinutes: _int(r['daily_goal_minutes']),
            sortOrder: _int(r['sort_order']),
            archived: Value(r['archived'] == true),
            updatedAt: Value(remoteAt),
            dirty: const Value(false),
          ),
        );
    return _Merge.applied;
  }

  Future<_Merge> _mergeTask(Map<String, Object?> r) async {
    final id = r['id']! as String;
    final remoteAt = _int(r['updated_at']);
    if (await _deletedLaterHere('tasks', id, remoteAt)) return _Merge.skipped;
    final local = await (_db.select(_db.tasks)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (local != null && local.updatedAt >= remoteAt) return _Merge.skipped;

    if (r['deleted'] == true) {
      await (_db.delete(_db.tasks)..where((t) => t.id.equals(id))).go();
      await _forgetTombstone('tasks', id);
      return local == null ? _Merge.skipped : _Merge.applied;
    }
    if (!await _hasSubject(r['subject_id'])) return _Merge.waitingForParent;
    await _forgetTombstone('tasks', id);

    final start = r['start_ms'] == null ? null : _time(r['start_ms']);
    if (local == null) {
      await _db
          .into(_db.tasks)
          .insert(
            TasksCompanion.insert(
              id: id,
              subjectId: Value(r['subject_id'] as String?),
              title: r['title']! as String,
              day: r['day']! as String,
              start: Value(start),
              done: Value(r['done'] == true),
              movedFrom: Value(r['moved_from'] as String?),
              state: Value(_taskState(r['state'])),
              createdAt: _time(r['created_ms']),
              updatedAt: Value(remoteAt),
              dirty: const Value(false),
            ),
          );
    } else {
      // 캘린더 일정 연결은 이 폰의 값을 그대로 둬요.
      await (_db.update(_db.tasks)..where((t) => t.id.equals(id))).write(
        TasksCompanion(
          subjectId: Value(r['subject_id'] as String?),
          title: Value(r['title']! as String),
          day: Value(r['day']! as String),
          start: Value(start),
          done: Value(r['done'] == true),
          movedFrom: Value(r['moved_from'] as String?),
          state: Value(_taskState(r['state'])),
          updatedAt: Value(remoteAt),
          dirty: const Value(false),
        ),
      );
    }
    return _Merge.applied;
  }

  Future<_Merge> _mergeNote(Map<String, Object?> r) async {
    final id = r['id']! as String;
    final remoteAt = _int(r['updated_at']);
    if (await _deletedLaterHere('notes', id, remoteAt)) return _Merge.skipped;
    final local = await (_db.select(_db.notes)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (local != null && local.updatedAt >= remoteAt) return _Merge.skipped;

    if (r['deleted'] == true) {
      await (_db.delete(_db.notes)..where((t) => t.id.equals(id))).go();
      await _forgetTombstone('notes', id);
      return local == null ? _Merge.skipped : _Merge.applied;
    }
    await _forgetTombstone('notes', id);
    await _db
        .into(_db.notes)
        .insertOnConflictUpdate(
          NotesCompanion.insert(
            id: id,
            day: r['day']! as String,
            kind: r['kind']! as String,
            body: r['body']! as String,
            start: Value(r['start_ms'] == null ? null : _time(r['start_ms'])),
            end: Value(r['end_ms'] == null ? null : _time(r['end_ms'])),
            createdAt: _time(r['created_ms']),
            updatedAt: Value(remoteAt),
            dirty: const Value(false),
          ),
        );
    return _Merge.applied;
  }

  Future<_Merge> _mergeSession(Map<String, Object?> r) async {
    final uid = r['id']! as String;
    final remoteAt = _int(r['updated_at']);
    if (await _deletedLaterHere('study_sessions', uid, remoteAt)) return _Merge.skipped;
    final local = await (_db.select(_db.studySessions)..where((t) => t.uid.equals(uid))).getSingleOrNull();
    if (local != null && local.updatedAt >= remoteAt) return _Merge.skipped;

    if (r['deleted'] == true) {
      await (_db.delete(_db.studySessions)..where((t) => t.uid.equals(uid))).go();
      await _forgetTombstone('study_sessions', uid);
      return local == null ? _Merge.skipped : _Merge.applied;
    }
    if (!await _hasSubject(r['subject_id'])) return _Merge.waitingForParent;
    await _forgetTombstone('study_sessions', uid);

    final companion = StudySessionsCompanion(
      subjectId: Value(r['subject_id'] as String?),
      taskId: Value(r['task_id'] as String?),
      start: Value(_time(r['start_ms'])),
      end: Value(_time(r['end_ms'])),
      uid: Value(uid),
      updatedAt: Value(remoteAt),
      dirty: const Value(false),
    );
    if (local == null) {
      await _db.into(_db.studySessions).insert(companion);
    } else {
      await (_db.update(_db.studySessions)..where((t) => t.id.equals(local.id))).write(companion);
    }
    return _Merge.applied;
  }

  Future<_Merge> _mergeSetting(Map<String, Object?> r) async {
    final key = r['key']! as String;
    if (!SyncKeys.isSyncedSetting(key)) return _Merge.skipped;
    final remoteAt = _int(r['updated_at']);
    final local = await (_db.select(_db.settings)..where((t) => t.key.equals(key))).getSingleOrNull();
    if (local != null && local.updatedAt >= remoteAt) return _Merge.skipped;
    if (r['deleted'] == true) {
      await (_db.delete(_db.settings)..where((t) => t.key.equals(key))).go();
      return local == null ? _Merge.skipped : _Merge.applied;
    }
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: key,
            value: r['value']! as String,
            updatedAt: Value(remoteAt),
            dirty: const Value(false),
          ),
        );
    return _Merge.applied;
  }

  static int _int(Object? v) => switch (v) {
    final int i => i,
    final num n => n.toInt(),
    final String s => int.parse(s),
    _ => throw FormatException('정수가 아니에요: $v'),
  };

  static DateTime _time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(_int(ms));

  /// 할 일 상태('hold' · 'drop'). 모르는 값(새 판 앱이 쓴 것)은 진행 중(null)으로 받아요.
  static String? _taskState(Object? v) => TaskState.parse(v is String ? v : null).stored;
}
