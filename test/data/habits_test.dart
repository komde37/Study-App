import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/data/sync/sync_engine.dart';
import 'package:study_planner/features/home/home_state.dart';

import '../support/fake_sync_remote.dart';

/// 습관(해빗 트래커, 3차): 빠른 기록 표에 습관 · 한 날로 적어요. 시간표 메모에는 안 나오고, 다른 폰에도 가요.
///
/// 기준: 2026-12-09 수요일(이번 주 월요일 12-07).
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  final now = DateTime(2026, 12, 9, 20);
  final mon = DateTime(2026, 12, 7);
  final tue = DateTime(2026, 12, 8);
  final wed = DateTime(2026, 12, 9);

  HomeViewData view(StudyState s) => HomeViewData.live(now: now, study: s, healthAccess: null);

  test('습관을 더하고 한 날을 표시 · 취소하고, 지우면 한 날 기록도 함께 지워요', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = StudyRepository(db, clock: () => now);
    // 지난달에 만든 습관도 늘 읽어요.
    final walk = await repo.addHabit('30분 걷기', DateTime(2026, 11, 2));
    final water = await repo.addHabit('물 마시기', wed);
    await repo.setHabitDone(walk, mon, true);
    await repo.setHabitDone(walk, wed, true);
    await repo.setHabitDone(walk, wed, true); // 두 번 눌러도 한 칸이에요.
    await repo.setHabitDone(water, tue, true);
    await repo.setHabitDone(water, tue, false);

    var v = view(await repo.load(now));
    expect(v.habits.map((h) => h.body), ['30분 걷기', '물 마시기']);
    expect([mon, tue, wed].map((d) => v.habitDone(walk, d)), [true, false, true]);
    expect(v.habitDone(water, tue), isFalse);
    // 시간표 아래 메모에는 습관 · 한 날이 없어요.
    expect(v.notesOn(wed), isEmpty);
    expect(v.notesOn(DateTime(2026, 11, 2)), isEmpty);

    await repo.deleteHabit(walk);
    v = view(await repo.load(now));
    expect(v.habits.map((h) => h.body), ['물 마시기']);
    expect((await db.select(db.notes).get()).where((n) => n.body == walk), isEmpty);
  });

  test('습관과 한 날이 다른 폰으로 가고, 지운 것도 가요', () async {
    final server = FakeSyncRemote();
    final a = AppDatabase(NativeDatabase.memory());
    final b = AppDatabase(NativeDatabase.memory());
    addTearDown(a.close);
    addTearDown(b.close);
    final repoA = StudyRepository(a, clock: () => now);
    final repoB = StudyRepository(b, clock: () => now);
    final walk = await repoA.addHabit('30분 걷기', mon);
    await repoA.setHabitDone(walk, mon, true);
    await SyncEngine(a, server, clock: () => now).sync(userId: 'user-1');
    expect(
      {for (final r in server.tables['notes']!.values) r['id']: r['kind']},
      {walk: 'habit', 'hc.2026-12-07.$walk': 'habitCheck'},
    );

    await SyncEngine(b, server, clock: () => now).sync(userId: 'user-1');
    var v = view(await repoB.load(now));
    expect(v.habits.single.body, '30분 걷기');
    expect(v.habitDone(walk, mon), isTrue);

    // 두 폰에서 같은 날을 눌러도 한 칸이에요. B에서 화요일을 표시하고 월요일을 취소해요.
    await repoB.setHabitDone(walk, tue, true);
    await repoB.setHabitDone(walk, mon, false);
    await SyncEngine(b, server, clock: () => now).sync(userId: 'user-1');
    await SyncEngine(a, server, clock: () => now).sync(userId: 'user-1');
    v = view(await repoA.load(now));
    expect([mon, tue].map((d) => v.habitDone(walk, d)), [false, true]);

    // A에서 습관을 지우면 B에서도 사라져요.
    await repoA.deleteHabit(walk);
    await SyncEngine(a, server, clock: () => now).sync(userId: 'user-1');
    await SyncEngine(b, server, clock: () => now).sync(userId: 'user-1');
    v = view(await repoB.load(now));
    expect(v.habits, isEmpty);
    expect(v.habitDone(walk, tue), isFalse);
  });
}
