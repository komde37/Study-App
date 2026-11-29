import 'package:flutter_test/flutter_test.dart';
import 'package:suheom_planner/domain/health_summary.dart';

void main() {
  final now = DateTime(2026, 11, 28, 12, 0);

  test('수면은 깬 날, 운동은 시작한 날로 묶고 오늘 카드는 어젯밤 수면·어제 운동', () {
    final r = summarizeForHome([
      HealthRecord(HealthKind.sleep, DateTime(2026, 11, 27, 23, 50), DateTime(2026, 11, 28, 7, 0)),
      HealthRecord(HealthKind.exercise, DateTime(2026, 11, 27, 19, 0), DateTime(2026, 11, 27, 19, 35)),
      HealthRecord(HealthKind.steps, DateTime(2026, 11, 28, 9, 0), DateTime(2026, 11, 28, 10, 0), 3000),
      HealthRecord(HealthKind.hrv, DateTime(2026, 11, 28, 6, 30), DateTime(2026, 11, 28, 6, 31), 50),
      HealthRecord(HealthKind.hrv, DateTime(2026, 11, 28, 6, 40), DateTime(2026, 11, 28, 6, 41), 56),
    ], now);
    expect(r.today.sleepMinutes, 430);
    expect(r.today.exerciseMinutes, 35);
    expect(r.today.steps, 3000);
    expect(r.today.hrv, 53);
  });

  test('지난날 걸음은 지금과 같은 시각까지만 세요', () {
    final r = summarizeForHome([
      HealthRecord(HealthKind.steps, DateTime(2026, 11, 27, 9, 0), DateTime(2026, 11, 27, 10, 0), 4000),
      HealthRecord(HealthKind.steps, DateTime(2026, 11, 27, 18, 0), DateTime(2026, 11, 27, 19, 0), 5000),
    ], now);
    expect(r.history, hasLength(1));
    expect(r.history.single.steps, 4000);
  });

  test('기록이 없는 날은 기준에서 빼고, 28일 넘은 기록은 쓰지 않아요', () {
    final r = summarizeForHome([
      HealthRecord(HealthKind.sleep, DateTime(2026, 10, 1, 0), DateTime(2026, 10, 1, 7)),
      HealthRecord(HealthKind.sleep, DateTime(2026, 11, 20, 0), DateTime(2026, 11, 20, 7)),
    ], now);
    expect(r.history, hasLength(1));
    expect(r.history.single.sleepMinutes, 420);
    expect(r.today.hrv, isNull);
  });
}
