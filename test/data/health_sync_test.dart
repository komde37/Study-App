import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/health/health_store.dart';
import 'package:study_planner/domain/health_days.dart';

import '../support/fake_health_source.dart';

void main() {
  final d28 = DateTime(2026, 11, 28);
  DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);

  late AppDatabase db;
  late FakeHealthSource source;

  setUp(() {
    db = memoryDb();
    source = FakeHealthSource(
      state: HealthAccess.granted,
      samples: steadyLife(lastDay: d28),
    );
  });
  tearDown(() => db.close());

  test('하루 기록을 저장하고 그대로 꺼내요', () async {
    final store = HealthStore(db);
    final r = DayRecord(
      day: d28,
      sleepMinutes: 430,
      hrv: 52.5,
      stepsByHour: List.generate(24, (h) => h * 10.0),
      workoutMinutesByHour: List.filled(24, 0.0),
    );
    await store.save([r, DayRecord(day: DateTime(2026, 11, 27))], t(28, 9));
    final back = await store.load(DateTime(2026, 11, 27), d28);
    expect(back.length, 2);
    expect(back[d28]!.record.sleepMinutes, 430);
    expect(back[d28]!.record.hrv, 52.5);
    expect(back[d28]!.record.stepsByHour![23], 230);
    expect(back[d28]!.fetchedAt, t(28, 9));
    expect(back[DateTime(2026, 11, 27)]!.record.hasAnyData, isFalse);
  });

  test('처음에는 오늘과 지난 28일을 한 번에 읽어요(첫날 전날 18시부터)', () async {
    final sync = syncWith(source, db);
    expect(await sync.cached(t(28, 14, 10)), isNull);

    final snap = await sync.sync(t(28, 14, 10));
    expect(source.reads.single, (DateTime(2026, 10, 30, 18), t(28, 14, 10)));
    expect(snap.history.length, 28);
    expect(snap.today.sleepMinutes, 430);
    expect(snap.condition.score, isNotNull);
  });

  test('다음부터는 아직 안 정해진 날만 다시 읽어요', () async {
    final sync = syncWith(source, db);
    await sync.sync(t(28, 14, 10));

    // 같은 날 다시: 오늘과 어제만(그제는 오늘 읽었으니 정해졌어요).
    await sync.sync(t(28, 20));
    expect(source.reads.last.$1, sleepWindowOf(DateTime(2026, 11, 27)).start);

    // 이틀 뒤: 27일은 28일에 읽어서 아직 안 정해졌으니 27일부터.
    await sync.sync(t(30, 8));
    expect(source.reads.last.$1, sleepWindowOf(DateTime(2026, 11, 27)).start);

    // 같은 날 다시: 이제 28일까지 정해져서 29일부터.
    await sync.sync(t(30, 9));
    expect(source.reads.last.$1, sleepWindowOf(DateTime(2026, 11, 29)).start);
    expect(source.reads.length, 4);
  });

  test('저장된 값은 건강앱 없이도 바로 보여요', () async {
    final sync = syncWith(source, db);
    await sync.sync(t(28, 14, 10));
    source.readError = StateError('꺼짐');
    final cached = await syncWith(source, db).cached(t(28, 15));
    expect(cached!.today.sleepMinutes, 430);
    expect(cached.history.length, 28);
  });

  test('최근 며칠 운동이 없어도 운동하는 사람이면 0분으로 적어요', () async {
    final sync = syncWith(source, db);
    await sync.sync(t(28, 14, 10));
    // 29일부터는 운동 없이 지내요.
    source.samples = [
      for (final s in steadyLife(lastDay: DateTime(2026, 11, 30)))
        if (s.kind != SampleKind.workout) s,
    ];
    final snap = await sync.sync(t(30, 21));
    expect(snap.today.workoutMinutes, 0);
  });

  test('평소 기준에 쓰지 않는 오래된 요약은 지워요(오늘 포함 29일만 남겨요)', () async {
    final store = HealthStore(db);
    await store.save([DayRecord(day: DateTime(2026, 10, 1), sleepMinutes: 400)], t(1, 9));
    await store.save([DayRecord(day: DateTime(2026, 10, 30), sleepMinutes: 400)], t(1, 9));
    await syncWith(source, db).sync(t(28, 9));
    final all = await store.load(DateTime(2026, 1, 1), d28);
    expect(all.keys.reduce((a, b) => a.isBefore(b) ? a : b), DateTime(2026, 10, 31));
    expect(all.length, 29);
  });
}
