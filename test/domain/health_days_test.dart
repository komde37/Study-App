import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/health/health_loader.dart';
import 'package:study_planner/domain/health_days.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

void main() {
  final d27 = DateTime(2026, 11, 27);
  final d28 = DateTime(2026, 11, 28);
  DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);

  DayRecord dayOf(List<HealthSample> samples, DateTime day, {DateTime? first, int days = 3}) {
    final start = first ?? DateTime(2026, 11, 26);
    final records = buildDayRecords(firstDay: start, days: days, samples: samples);
    return records.firstWhere((r) => r.day == day);
  }

  group('수면', () {
    test('밤잠은 깨어난 날에 들어가요', () {
      final s = [
        HealthSample(SampleKind.asleep, t(27, 23), t(28, 2)),
        HealthSample(SampleKind.asleep, t(28, 2), t(28, 7)),
      ];
      expect(dayOf(s, d28).sleepMinutes, 480);
      expect(dayOf(s, d27).sleepMinutes, isNull);
    });

    test('폰과 워치가 같은 잠을 적어도 한 번만 세요', () {
      final s = [
        HealthSample(SampleKind.asleep, t(27, 23), t(28, 7)),
        HealthSample(SampleKind.asleep, t(28, 0), t(28, 6)),
      ];
      expect(dayOf(s, d28).sleepMinutes, 480);
    });

    test('단계 기록이 없으면 잠자리 시간을 써요', () {
      final inBed = [HealthSample(SampleKind.inBed, t(27, 23), t(28, 7, 30))];
      expect(dayOf(inBed, d28).sleepMinutes, 510);

      final both = [...inBed, HealthSample(SampleKind.asleep, t(27, 23, 20), t(28, 7))];
      expect(dayOf(both, d28).sleepMinutes, 460);
    });

    test('낮잠은 그날, 저녁 7시에 시작한 잠은 다음 날', () {
      final s = [
        HealthSample(SampleKind.asleep, t(27, 14), t(27, 15)),
        HealthSample(SampleKind.asleep, t(27, 19), t(28, 2)),
      ];
      expect(dayOf(s, d27).sleepMinutes, 60);
      expect(dayOf(s, d28).sleepMinutes, 420);
    });
  });

  group('운동', () {
    test('자정을 넘긴 운동은 두 날에 나눠 넣고, 겹친 운동은 한 번만', () {
      final s = [
        HealthSample(SampleKind.workout, t(27, 23, 30), t(28, 0, 30)),
        HealthSample(SampleKind.workout, t(28, 0, 10), t(28, 0, 20)),
      ];
      expect(dayOf(s, d27).whole.workoutMinutes, 30);
      expect(dayOf(s, d28).whole.workoutMinutes, 30);
    });

    test('운동 기록을 쓰는 사람은 안 한 날이 0분, 아예 안 쓰면 비어 있어요', () {
      final s = [HealthSample(SampleKind.workout, t(27, 19), t(27, 19, 40))];
      expect(dayOf(s, d28).whole.workoutMinutes, 0);
      expect(dayOf(const [], d28).whole.workoutMinutes, isNull);
    });
  });

  test('심박 변이는 수면 구간의 평균', () {
    final s = [
      HealthSample(SampleKind.hrv, t(28, 3), t(28, 3), 40),
      HealthSample(SampleKind.hrv, t(28, 6), t(28, 6), 60),
      HealthSample(SampleKind.hrv, t(28, 20), t(28, 20), 99), // 다음 날 구간
    ];
    expect(dayOf(s, d28).hrv, 50);
  });

  group('걸음', () {
    final s = [
      HealthSample(SampleKind.steps, t(28, 8), t(28, 9), 1200),
      HealthSample(SampleKind.steps, t(28, 9), t(28, 10), 600),
    ];

    test('시간별로 모으고, 기록이 없는 날은 비어 있어요', () {
      final r = dayOf(s, d28);
      expect(r.stepsByHour![8], 1200);
      expect(r.whole.steps, 1800);
      expect(dayOf(s, d27).stepsByHour, isNull);
    });

    test('지금 시각까지만 세면 걸치는 시간은 비율로', () {
      final r = dayOf(s, d28);
      expect(r.upTo(9 * 60).steps, 1200);
      expect(r.upTo(9 * 60 + 30).steps, 1500);
      expect(r.upTo(8 * 60).steps, 0);
    });
  });

  group('HealthSnapshot', () {
    test('오늘은 지금까지 전부, 지난 날은 같은 시각까지', () {
      final now = t(28, 14, 30);
      // 건강앱은 마지막 한 시간을 지금까지만 합쳐 줘요(14시~14시 30분 250걸음).
      final samples = [
        for (final x in steadyLife(lastDay: d28))
          if (x.start.isBefore(now))
            x.kind == SampleKind.steps && x.start == t(28, 14) ? HealthSample(SampleKind.steps, x.start, now, 250) : x,
      ];
      final records = buildDayRecords(firstDay: DateTime(2026, 10, 31), days: 29, samples: samples);
      final snap = HealthSnapshot.fromRecords(records, now);
      // 8~13시 6시간 + 14시 반 시간: 3,250걸음
      expect(snap.today.steps, 3250);
      expect(snap.history.length, 28);
      expect(snap.history.last.steps, 3250);
      expect(snap.history.last.workoutMinutes, 0);
      expect(snap.today.sleepMinutes, 430);

      final c = snap.condition;
      expect(c.score, 70);
      expect(c.stepsTrend, Trend.flat);
      expect(c.summary, '평소와 비슷해요');
    });

    test('기록이 없는 날은 기준에서 빼서, 7일이 안 되면 기준 만드는 중', () {
      final records = buildDayRecords(
        firstDay: DateTime(2026, 10, 31),
        days: 29,
        samples: steadyLife(lastDay: d28, days: 5),
      );
      final snap = HealthSnapshot.fromRecords(records, t(28, 22));
      expect(snap.history.length, 4);
      expect(snap.condition.buildingBaseline, isTrue);
    });
  });

  test('오늘과 지난 28일을 한 번에 읽어요(첫날 전날 18시부터)', () async {
    final source = FakeHealthSource(samples: steadyLife(lastDay: d28));
    final now = t(28, 14, 10);
    final snap = await loadHealthSnapshot(source, now);
    expect(source.reads.single, (DateTime(2026, 10, 30, 18), now));
    expect(snap.history.length, 28);
    expect(snap.condition.score, isNotNull);
  });
}
