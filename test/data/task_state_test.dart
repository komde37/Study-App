import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/data/sync/sync_engine.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_sync_remote.dart';

/// 불렛저널 옮기기(3차): 회고에서 못 한 일을 보류(<) · 제외(–)로 정하면 시간표 · 알림에서 빠지고,
/// 보류는 보류함에, 제외는 그날 기록에 남아요. 다른 폰에도 같이 가요.
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  final wed = DateTime(2026, 12, 9);
  final now = DateTime(2026, 12, 9, 20);

  test('보류한 할 일은 날짜와 상관없이 보류함에, 제외한 할 일은 그날 제외 목록에 있어요', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = StudyRepository(db, clock: () => now);
    await repo.addTask(title: '보고서 초안', day: wed, start: DateTime(2026, 12, 9, 21));
    await repo.addTask(title: '장보기', day: wed);
    // 지난달에 보류한 할 일도 보류함에 있어요(이번 주 밖).
    await repo.addTask(title: '책장 정리', day: DateTime(2026, 11, 3));

    var s = await repo.load(now);
    final report = s.tasks.firstWhere((t) => t.title == '보고서 초안');
    final shopping = s.tasks.firstWhere((t) => t.title == '장보기');
    expect(report.state, TaskState.open);
    await repo.updateTask(report.copyWith(state: TaskState.dropped));
    await repo.updateTask(shopping.copyWith(state: TaskState.held));
    final old = (await repo.tasksBetween(DateTime(2026, 11, 3), DateTime(2026, 11, 3))).single;
    await repo.updateTask(old.copyWith(state: TaskState.held));

    s = await repo.load(now);
    expect(s.tasks, isEmpty);
    expect(s.held.map((t) => t.title), ['장보기', '책장 정리']);
    expect(s.held.every((t) => t.state == TaskState.held), isTrue);
    expect(s.dropped.single.title, '보고서 초안');
    expect(s.dropped.single.start, DateTime(2026, 12, 9, 21));
    // 알림 · 일정 변경 확인에 쓰는 목록에도 없어요.
    expect(await repo.tasksBetween(DateTime(2026, 11, 1), DateTime(2026, 12, 31)), isEmpty);

    // 보류함에서 금요일로 꺼내면 시간 없이 금요일 할 일이 되고, 처음 날을 기억해요.
    final fri = DateTime(2026, 12, 11);
    await repo.updateTask(s.held.first.moveTo(day: fri).copyWith(state: TaskState.open));
    s = await repo.load(now);
    final back = s.tasks.single;
    expect((back.title, back.onDay, back.start, back.movedFrom), ('장보기', fri, null, wed));
    expect(s.held.single.title, '책장 정리');
  });

  test('보류 · 제외가 다른 폰으로 가고, 되돌린 것도 가요', () async {
    final server = FakeSyncRemote();
    final a = AppDatabase(NativeDatabase.memory());
    final b = AppDatabase(NativeDatabase.memory());
    addTearDown(a.close);
    addTearDown(b.close);
    var t = now;
    final repoA = StudyRepository(a, clock: () => t);
    await repoA.addTask(title: '장보기', day: wed);
    await repoA.addTask(title: '안 읽은 메일 정리', day: wed);
    var s = await repoA.load(now);
    await repoA.updateTask(s.tasks.firstWhere((x) => x.title == '장보기').copyWith(state: TaskState.held));
    await repoA.updateTask(s.tasks.firstWhere((x) => x.title == '안 읽은 메일 정리').copyWith(state: TaskState.dropped));

    await SyncEngine(a, server, clock: () => t).sync(userId: 'user-1');
    expect(
      {for (final r in server.tables['tasks']!.values) r['title']: r['state']},
      {'장보기': 'hold', '안 읽은 메일 정리': 'drop'},
    );
    await SyncEngine(b, server, clock: () => t).sync(userId: 'user-1');
    final repoB = StudyRepository(b, clock: () => t);
    s = await repoB.load(now);
    expect(s.tasks, isEmpty);
    expect(s.held.single.title, '장보기');
    expect(s.dropped.single.title, '안 읽은 메일 정리');

    // B에서 제외를 되돌리면 A에서도 다시 할 일이에요.
    t = t.add(const Duration(minutes: 1));
    await repoB.updateTask(s.dropped.single.copyWith(state: TaskState.open));
    await SyncEngine(b, server, clock: () => t).sync(userId: 'user-1');
    await SyncEngine(a, server, clock: () => t).sync(userId: 'user-1');
    s = await repoA.load(now);
    expect(s.tasks.single.title, '안 읽은 메일 정리');
    expect(s.dropped, isEmpty);
  });

  test('이번 주 할 일: 이번 주 · 다음 주 것과 지난주까지 못 한 것을 읽고, 알림 목록에는 없어요(다른 폰에도 가요)', () async {
    final server = FakeSyncRemote();
    final a = AppDatabase(NativeDatabase.memory());
    final b = AppDatabase(NativeDatabase.memory());
    addTearDown(a.close);
    addTearDown(b.close);
    final repoA = StudyRepository(a, clock: () => now);
    final mon = DateTime(2026, 12, 7);
    final nextMon = DateTime(2026, 12, 14);
    await repoA.addTask(title: '은행 서류', day: mon, state: TaskState.week);
    await repoA.addTask(title: '여행 짐', day: nextMon, state: TaskState.week);
    await repoA.addTask(title: '이력서', day: DateTime(2026, 11, 23), state: TaskState.week);
    final done = await repoA.addTask(title: '세탁소', day: DateTime(2026, 11, 30), state: TaskState.week);
    await repoA.setTaskDone(done, true);
    // 3주 뒤 것은 아직 안 읽어요.
    await repoA.addTask(title: '먼 일', day: DateTime(2026, 12, 21), state: TaskState.week);

    var s = await repoA.load(now);
    expect(s.weekTasks.map((t) => t.title), ['은행 서류', '여행 짐', '이력서']);
    expect(s.weekTasks.every((t) => t.state == TaskState.week && t.start == null), isTrue);
    expect(s.tasks, isEmpty);
    expect(await repoA.tasksBetween(DateTime(2026, 11, 1), DateTime(2026, 12, 31)), isEmpty);

    await SyncEngine(a, server, clock: () => now).sync(userId: 'user-1');
    expect(server.tables['tasks']!.values.map((r) => r['state']).toSet(), {'week'});
    await SyncEngine(b, server, clock: () => now).sync(userId: 'user-1');
    s = await StudyRepository(b, clock: () => now).load(now);
    expect(s.weekTasks.map((t) => t.title), ['은행 서류', '여행 짐', '이력서']);
  });

  test('모르는 상태(새 판 앱이 쓴 것)는 진행 중으로 받아요', () async {
    final server = FakeSyncRemote();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    // 나중 판 서버가 새 상태를 받게 되면 이 판 앱에도 그런 줄이 올 수 있어요.
    await server.upsert('tasks', [
      {
        'id': 't1',
        'subject_id': null,
        'title': '장보기',
        'day': '2026-12-09',
        'start_ms': null,
        'done': false,
        'created_ms': 1,
        'moved_from': null,
        'state': 'someday',
        'deleted': false,
        'updated_at': 5,
      },
    ]);
    await SyncEngine(db, server, clock: () => now).sync(userId: 'user-1');
    final s = await StudyRepository(db, clock: () => now).load(now);
    expect(s.tasks.single.title, '장보기');
    expect(s.tasks.single.state, TaskState.open);
  });
}
