import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/data/sync/sync_engine.dart';

import '../support/fake_sync_remote.dart';

/// 3차(범용 일정 앱): 할 일과 타이머 기록은 분류(옛 과목) 없이도 저장 · 동기화돼요.
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  final day = DateTime(2026, 12, 10);
  final readAt = DateTime(2026, 12, 10, 20);

  test('분류 없이 할 일을 적고, 그 할 일로 타이머를 재요', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = StudyRepository(db, clock: () => readAt);

    final id = await repo.addTask(title: '장보기', day: day, start: DateTime(2026, 12, 10, 18));
    await repo.addTask(title: '보고서 초안', day: day);
    await repo.startTimer(taskId: id, now: DateTime(2026, 12, 10, 18));
    await repo.stopTimer(DateTime(2026, 12, 10, 18, 40));

    final s = await repo.load(readAt);
    expect(s.subjects, isEmpty);
    expect([for (final t in s.tasks) (t.title, t.subjectId)], [('장보기', null), ('보고서 초안', null)]);
    expect(s.sessions.single.subjectId, isNull);
    expect(s.sessions.single.taskId, id);
    expect(await repo.tasksBetween(day, day), hasLength(2));
  });

  test('분류를 지워도 그 분류의 할 일은 "분류 없음"으로 남아요', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = StudyRepository(db, clock: () => readAt);
    final work = await repo.addSubject(name: '업무', dailyGoalMinutes: 0);
    await repo.addTask(subjectId: work.id, title: '회의 자료', day: day);
    await repo.addTask(title: '장보기', day: day);

    await repo.archiveSubject(work.id);
    final s = await repo.load(readAt);
    expect(s.subjects, isEmpty);
    expect([for (final t in s.tasks) (t.title, t.subjectId)], unorderedEquals([('회의 자료', null), ('장보기', null)]));
    expect(await repo.tasksBetween(day, day), hasLength(2));
  });

  test('분류 없는 할 일과 타이머 기록이 다른 폰으로 와요', () async {
    final server = FakeSyncRemote();
    final a = AppDatabase(NativeDatabase.memory());
    final b = AppDatabase(NativeDatabase.memory());
    addTearDown(a.close);
    addTearDown(b.close);
    final repoA = StudyRepository(a, clock: () => readAt);
    final id = await repoA.addTask(title: '장보기', day: day);
    await repoA.startTimer(taskId: id, now: DateTime(2026, 12, 10, 9));
    await repoA.stopTimer(DateTime(2026, 12, 10, 9, 30));

    await SyncEngine(a, server, clock: () => readAt).sync(userId: 'user-1');
    expect(server.tables['tasks']!.values.single['subject_id'], isNull);
    final got = await SyncEngine(b, server, clock: () => readAt).sync(userId: 'user-1');
    expect(got.pulled, 2);

    final s = await StudyRepository(b, clock: () => readAt).load(readAt);
    expect(s.tasks.single.title, '장보기');
    expect(s.tasks.single.subjectId, isNull);
    expect(s.sessions.single.subjectId, isNull);
    expect(s.sessions.single.end, DateTime(2026, 12, 10, 9, 30));
  });

  test('다가오는 날은 정하지 않아도 되고, 지우면 다른 폰에서도 지워져요', () async {
    final server = FakeSyncRemote();
    final a = AppDatabase(NativeDatabase.memory());
    final b = AppDatabase(NativeDatabase.memory());
    addTearDown(a.close);
    addTearDown(b.close);
    var now = DateTime(2026, 12, 10, 9);
    final repoA = StudyRepository(a, clock: () => now);
    final repoB = StudyRepository(b, clock: () => now);
    expect((await repoA.load(readAt)).exam, isNull);

    await repoA.setExam('제주 여행', DateTime(2027, 1, 15));
    await SyncEngine(a, server, clock: () => now).sync(userId: 'user-1');
    await SyncEngine(b, server, clock: () => now).sync(userId: 'user-1');
    expect((await repoB.load(readAt)).exam?.label, '제주 여행');

    now = DateTime(2026, 12, 10, 10);
    await repoA.clearExam();
    expect((await repoA.load(readAt)).exam, isNull);
    await SyncEngine(a, server, clock: () => now).sync(userId: 'user-1');
    expect(server.tables['settings']!.values.where((r) => r['deleted'] == true), hasLength(2));
    await SyncEngine(b, server, clock: () => now).sync(userId: 'user-1');
    expect((await repoB.load(readAt)).exam, isNull);
  });
}
