import 'package:flutter_test/flutter_test.dart';
import 'package:suheom_planner/domain/baseline.dart';
import 'package:suheom_planner/domain/condition_score.dart';
import 'package:suheom_planner/domain/models.dart';

List<DailyHealth> history(int days, {double? hrv = 42}) => List.generate(
      days,
      (_) => DailyHealth(sleepMinutes: 390, exerciseMinutes: 32, steps: 7500, hrv: hrv),
    );

void main() {
  group('평소 기준 비교(10% 규칙)', () {
    test('10% 넘게 많으면 up, 적으면 down, 그 사이는 flat', () {
      expect(compareToBaseline(111, 100), Trend.up);
      expect(compareToBaseline(110, 100), Trend.flat);
      expect(compareToBaseline(90, 100), Trend.flat);
      expect(compareToBaseline(89, 100), Trend.down);
    });

    test('평소 값이 0이면 오늘 값이 있을 때만 up', () {
      expect(compareToBaseline(10, 0), Trend.up);
      expect(compareToBaseline(0, 0), Trend.flat);
    });

    test('기준은 최근 28일만 써요', () {
      final old = List.generate(
        10,
        (_) => const DailyHealth(sleepMinutes: 100, exerciseMinutes: 0, steps: 0),
      );
      final base = HealthBaseline.fromHistory([...old, ...history(28)])!;
      expect(base.days, 28);
      expect(base.sleepMinutes, 390);
    });
  });

  group('컨디션 점수', () {
    test('평소와 똑같으면 70점', () {
      final result = computeCondition(
        today: const DailyHealth(sleepMinutes: 390, exerciseMinutes: 32, steps: 7500, hrv: 42),
        history: history(28),
      );
      expect((result as ConditionScore).score, 70);
      expect(result.headline, '평소와 비슷해요');
    });

    test('예시 데이터(수면 7:10, 운동 35분, 걸음 6,200, HRV 53)는 82점', () {
      final result = computeCondition(
        today: const DailyHealth(sleepMinutes: 430, exerciseMinutes: 35, steps: 6200, hrv: 53),
        history: history(28),
      );
      expect((result as ConditionScore).score, 82);
      expect(result.headline, '평소보다 좋아요');
    });

    test('워치가 없으면 수면 0.7, 활동 0.3으로 계산', () {
      // 수면 비율 1.2 → 90점, 활동 비율 1.0 → 70점 → 0.7*90 + 0.3*70 = 84
      final result = computeCondition(
        today: const DailyHealth(sleepMinutes: 468, exerciseMinutes: 32, steps: 7500),
        history: history(28, hrv: null),
      );
      expect((result as ConditionScore).score, 84);
    });

    test('기록이 7일보다 적으면 "기준 만드는 중"', () {
      final result = computeCondition(
        today: const DailyHealth(sleepMinutes: 430, exerciseMinutes: 35, steps: 6200),
        history: history(6),
      );
      expect(result, isA<ConditionBuilding>());
      expect((result as ConditionBuilding).daysCollected, 6);
    });

    test('항목 점수는 0~100을 넘지 않아요', () {
      expect(itemScore(3.0), 100);
      expect(itemScore(0.0), 0);
    });

    test('같은 입력에는 항상 같은 점수', () {
      const today = DailyHealth(sleepMinutes: 401, exerciseMinutes: 17, steps: 9123, hrv: 38.5);
      final a = computeCondition(today: today, history: history(28)) as ConditionScore;
      final b = computeCondition(today: today, history: history(28)) as ConditionScore;
      expect(a.score, b.score);
    });

    test('80 이상이면 +30분, 50 미만이면 -30분 제안', () {
      expect(goalAdjustmentMinutes(80), 30);
      expect(goalAdjustmentMinutes(79), 0);
      expect(goalAdjustmentMinutes(50), 0);
      expect(goalAdjustmentMinutes(49), -30);
    });
  });
}
