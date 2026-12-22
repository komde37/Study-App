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

  test('기록이 없던 날도 한 시간 뒤 다시 읽어요(삼성 헬스가 지난 기록을 나중에 넘겨줘도 들어와요)', () async {
    // 삼성 헬스 동기화를 켜기 전에 연결해서, 처음 읽을 때는 아무것도 없어요.
    final everyday = source.samples;
    source.samples = [];
    final sync = syncWith(source, db);
    var snap = await sync.sync(t(28, 14, 10));
    expect(snap.history, isEmpty);

    // 동기화를 켜자 오늘 기록이 먼저 넘어와요.
    source.samples = [
      for (final s in everyday)
        if (s.end.isAfter(t(28, 0))) s,
    ];
    snap = await sync.sync(t(28, 14, 40));
    expect(snap.today.sleepMinutes, 430);
    expect(snap.history, isEmpty);

    // 지난 4주 기록은 그 뒤에 넘어왔어요. 한 시간이 지나면 비어 있던 지난날도 다시 읽어서 평소 기준이 생겨요.
    source.samples = everyday;
    snap = await sync.sync(t(28, 15, 50));
    expect(source.reads.last.$1, sleepWindowOf(DateTime(2026, 10, 31)).start);
    expect(snap.history.length, 28);
    expect(snap.condition.buildingBaseline, isFalse);

    // 다 채워진 날은 다시 읽지 않아요.
    await sync.sync(t(28, 16, 30));
    expect(source.reads.last.$1, sleepWindowOf(DateTime(2026, 11, 27)).start);
  });

  test('기록이 하나도 없다가 지난 4주가 한꺼번에 넘어오면, 한 시간을 기다리지 않고 바로 다 읽어요', () async {
    final everyday = source.samples;
    source.samples = [];
    final sync = syncWith(source, db);
    await sync.sync(t(28, 14, 10));

    source.samples = everyday;
    final snap = await sync.sync(t(28, 14, 20));
    expect(snap.history.length, 28);
    expect(snap.condition.buildingBaseline, isFalse);
  });

  test('걸음만 있다가 수면이 나중에 넘어오기 시작하면, 지난 수면도 처음부터 다시 읽어요', () async {
    // 처음 연결할 때는 삼성 헬스가 걸음만 넘기고 있었어요. 그래서 비어 있는 날은 없어요.
    final all = source.samples;
    source.samples = [
      for (final s in all)
        if (s.kind == SampleKind.steps) s,
    ];
    final sync = syncWith(source, db);
    final before = await sync.sync(t(28, 14));
    expect(before.history.every((d) => d.sleepMinutes == null), isTrue);

    // 삼성 헬스에서 수면도 켰어요. 지난 수면까지 한꺼번에 넘어와요.
    source.samples = all;
    final after = await sync.sync(t(28, 14, 20));
    expect(after.history.length, 28);
    expect(after.history.every((d) => d.sleepMinutes == 430), isTrue);

    // 한 번 채운 뒤에는 다시 필요한 날만 읽어요.
    source.reads.clear();
    await sync.sync(t(28, 14, 30));
    expect(source.reads.single.$1, isNot(DateTime(2026, 10, 30, 18)));
  });

  test('허용한 항목이 바뀌면 처음부터 다시 읽어요(나중에 수면을 허용해도 지난 수면이 들어와요)', () async {
    source.granted = {HealthItem.steps};
    final sync = syncWith(source, db);
    var snap = await sync.sync(t(28, 14, 10));
    expect(snap.history.length, 28, reason: '걸음은 있어요');
    expect(snap.history.where((d) => d.sleepMinutes != null), isEmpty);

    // Health Connect에서 수면과 운동도 허용했어요. 30분 뒤라도 처음부터 다시 읽어요.
    source.granted = {HealthItem.steps, HealthItem.sleep, HealthItem.workout};
    snap = await sync.sync(t(28, 14, 40));
    expect(source.reads.last.$1, sleepWindowOf(DateTime(2026, 10, 31)).start);
    expect(snap.history.where((d) => d.sleepMinutes == 430).length, 28);
    expect(snap.history.first.workoutMinutes, 35);

    // 그대로면 다시 처음부터 읽지 않아요.
    await sync.sync(t(28, 14, 50));
    expect(source.reads.last.$1, sleepWindowOf(DateTime(2026, 11, 27)).start);

    // 운동 허용을 끊으면 저장해 둔 운동도 비워요.
    source.granted = {HealthItem.steps, HealthItem.sleep};
    snap = await sync.sync(t(28, 15));
    expect(snap.history.where((d) => d.workoutMinutes != null), isEmpty);
  });

  test('이전 판에서 비어 있게 저장된 날이 있으면 업데이트 뒤 처음 열 때 처음부터 다시 읽어요', () async {
    // 이전 판: 첫 연결 때 비어 있던 4주가 정해진 날로 저장돼 있어요. 허용 항목은 적어 두지 않았어요.
    final store = HealthStore(db);
    await store.save([for (var i = 28; i >= 2; i--) DayRecord(day: DateTime(2026, 11, 28 - i))], t(26, 9));
    final snap = await syncWith(source, db).sync(t(28, 14, 10));
    expect(source.reads.single.$1, sleepWindowOf(DateTime(2026, 10, 31)).start);
    expect(snap.history.length, 28);
  });

  test('읽다가 실패하면 허용 항목을 적지 않아서 다음에 다시 처음부터 읽어요', () async {
    final sync = syncWith(source, db);
    source.readError = StateError('rate limit');
    await expectLater(sync.sync(t(28, 14, 10)), throwsStateError);
    expect(await HealthStore(db).loadGrants(), isNull);

    source.readError = null;
    await sync.sync(t(28, 14, 12));
    expect(source.reads.last.$1, sleepWindowOf(DateTime(2026, 10, 31)).start);
    expect(await HealthStore(db).loadGrants(), 'hrv,sleep,steps,workout');
  });

  test('연결 확인: 처음부터 다시 읽고, 항목마다 기록 있는 날과 기록을 쓴 앱을 알려 줘요', () async {
    const samsung = 'com.sec.android.app.shealth';
    source.samples = [
      for (final s in steadyLife(lastDay: d28))
        if (s.kind != SampleKind.hrv)
          HealthSample(
            s.kind,
            s.start,
            s.end,
            s.value,
            s.kind == SampleKind.steps ? '$samsung, com.google.android.apps.fitness' : samsung,
          ),
    ];
    source.granted = {HealthItem.sleep, HealthItem.steps, HealthItem.workout};
    final sync = syncWith(source, db);
    await sync.sync(t(28, 14, 10));

    final check = await sync.check(t(28, 14, 20));
    expect(source.reads.last.$1, sleepWindowOf(DateTime(2026, 10, 31)).start, reason: '처음부터 다시 읽어요');
    expect(check.dayCount, 29);
    expect(check.daysWithData[HealthItem.sleep], 29);
    expect(check.daysWithData[HealthItem.steps], 29);
    expect(check.daysWithData[HealthItem.workout], 28, reason: '오늘 운동은 저녁 7시라 아직이에요');
    expect(check.daysWithData[HealthItem.hrv], 0);
    expect(check.sources[HealthItem.sleep], {samsung});
    expect(check.sources[HealthItem.steps], {samsung, 'com.google.android.apps.fitness'});
    expect(check.missing, [HealthItem.hrv]);
    expect(check.anyData, isTrue);
    expect(check.snapshot.today.sleepMinutes, 430);
  });

  test('연결 확인: iOS처럼 허용 여부를 모르면 빠진 항목 없이 기록만 알려 줘요', () async {
    source.granted = null;
    source.samples = [];
    final check = await syncWith(source, db).check(t(28, 14, 20));
    expect(check.granted, isNull);
    expect(check.missing, isEmpty);
    expect(check.anyData, isFalse);
    expect(check.daysWithData.values.every((n) => n == 0), isTrue);
  });

  test('연결을 끊으면 적어 둔 허용 항목도 지워요', () async {
    await syncWith(source, db).sync(t(28, 14, 10));
    final store = HealthStore(db);
    expect(await store.loadGrants(), isNotNull);
    await store.clear();
    expect(await store.loadGrants(), isNull);
    expect(await store.load(DateTime(2026, 1, 1), d28), isEmpty);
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
