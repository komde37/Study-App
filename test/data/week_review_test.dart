import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/data/sync/sync_engine.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_sync_remote.dart';

/// 주간 회고(3차): 한 주의 할 일을 모아 보고, 한 줄 회고를 그 주에 하나 남겨요.
///
/// 기준: 2026-12-09 수요일(이번 주 월요일 12-07, 지난주 월요일 11-30).
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  final now = DateTime(2026, 12, 9, 20);
  final mon = DateTime(2026, 12, 7);
  final lastMon = DateTime(2026, 11, 30);

  test('그 주의 할 일: 날이 있는 할 일 · 제외한 일 · 이번 주 할 일과 넘어온 못 한 일. 보류와 다른 주는 빼요', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = StudyRepository(db, clock: () => now);
    await repo.addTask(title: '수요일 보고서', day: DateTime(2026, 12, 9), start: DateTime(2026, 12, 9, 15));
    await repo.addTask(title: '월요일 회의 자료', day: mon);
    final dropped = await repo.addTask(title: '금요일 대청소', day: DateTime(2026, 12, 11));
    final held = await repo.addTask(title: '화요일 장보기', day: DateTime(2026, 12, 8));
    await repo.addTask(title: '은행 서류', day: mon, state: TaskState.week);
    await repo.addTask(title: '이력서', day: lastMon, state: TaskState.week);
    // 지난주 날 있는 일 · 다음 주 일은 이 주가 아니에요.
    await repo.addTask(title: '지난주 세금 신고', day: DateTime(2026, 12, 2));
    await repo.addTask(title: '다음 주 여행', day: DateTime(2026, 12, 14));
    var s = await repo.load(now);
    await repo.updateTask(s.tasks.firstWhere((t) => t.id == dropped).copyWith(state: TaskState.dropped));
    await repo.updateTask(s.tasks.firstWhere((t) => t.id == held).copyWith(state: TaskState.held));

    final week = await repo.tasksOfWeek(mon);
    // 날 순서, 같은 날은 시각 있는 것 먼저.
    expect(week.map((t) => t.title), ['이력서', '월요일 회의 자료', '은행 서류', '수요일 보고서', '금요일 대청소']);
    expect(week.firstWhere((t) => t.title == '금요일 대청소').state, TaskState.dropped);

    // 지난주 못 한(날 있는) 일은 개수만 읽어 둬요.
    s = await repo.load(now);
    expect(s.lastWeekUndone, 1);
    expect((await repo.tasksOfWeek(lastMon)).map((t) => t.title), ['이력서', '지난주 세금 신고']);
  });

  test('주간 회고는 그 주 월요일에 하나만 남고, 시간표 메모에는 안 나와요. 다른 폰에도 가요', () async {
    final server = FakeSyncRemote();
    final a = AppDatabase(NativeDatabase.memory());
    final b = AppDatabase(NativeDatabase.memory());
    addTearDown(a.close);
    addTearDown(b.close);
    final repoA = StudyRepository(a, clock: () => now);
    await repoA.setWeekReview(lastMon, '지난주는 회의가 많았어요');
    await repoA.setWeekReview(mon, '수요일 출장으로 운동을 못 함');
    await repoA.setWeekReview(mon, '수요일 출장으로 운동을 못 함, 다음 주는 아침에');
    await repoA.setReview(mon, '월요일 회고');

    var s = await repoA.load(now);
    final weekly = [
      for (final n in s.notes)
        if (n.kind == NoteKind.weekReview) (n.day, n.body),
    ];
    expect(weekly, [(lastMon, '지난주는 회의가 많았어요'), (mon, '수요일 출장으로 운동을 못 함, 다음 주는 아침에')]);

    await SyncEngine(a, server, clock: () => now).sync(userId: 'user-1');
    expect(server.tables['notes']!['weekreview.2026-12-07']!['kind'], 'weekReview');
    await SyncEngine(b, server, clock: () => now).sync(userId: 'user-1');
    final repoB = StudyRepository(b, clock: () => now);
    s = await repoB.load(now);
    expect(s.notes.where((n) => n.kind == NoteKind.weekReview).length, 2);

    // 비우면 지워요(다른 폰에서도).
    await repoB.setWeekReview(mon, '  ');
    await SyncEngine(b, server, clock: () => now).sync(userId: 'user-1');
    await SyncEngine(a, server, clock: () => now).sync(userId: 'user-1');
    s = await repoA.load(now);
    expect(
      [
        for (final n in s.notes)
          if (n.kind == NoteKind.weekReview) n.day,
      ],
      [lastMon],
    );
  });
}
