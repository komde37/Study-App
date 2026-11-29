import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/domain/condition_score.dart';
import 'package:study_planner/domain/models.dart';

List<DailyHealth> sameDays(int n, DailyHealth d) => List.filled(n, d);

void main() {
  const usual = DailyHealth(sleepMinutes: 400, workoutMinutes: 30, steps: 8000, hrv: 50);

  group('itemScore', () {
    test('평소와 같으면 70점', () => expect(itemScore(400, 400), 70));
    test('평소의 1.5배면 100점, 그 이상도 100점', () {
      expect(itemScore(600, 400), 100);
      expect(itemScore(900, 400), 100);
    });
    test('평소의 절반이면 40점', () => expect(itemScore(200, 400), 40));
    test('값이나 기준이 없으면 null', () {
      expect(itemScore(null, 400), isNull);
      expect(itemScore(400, null), isNull);
      expect(itemScore(400, 0), isNull);
    });
  });

  group('trendOf', () {
    test('10% 넘게 많으면 up', () => expect(trendOf(441, 400), Trend.up));
    test('10% 안이면 flat', () => expect(trendOf(430, 400), Trend.flat));
    test('10% 넘게 적으면 down', () => expect(trendOf(350, 400), Trend.down));
  });

  group('computeCondition', () {
    test('기록이 7일보다 적으면 기준 만드는 중', () {
      final r = computeCondition(today: usual, history: sameDays(6, usual));
      expect(r.buildingBaseline, isTrue);
      expect(r.score, isNull);
      expect(r.summary, '기준 만드는 중');
    });

    test('모든 항목이 평소와 같으면 70점', () {
      final r = computeCondition(today: usual, history: sameDays(28, usual));
      expect(r.score, 70);
      expect(r.summary, '평소와 비슷해요');
      expect(r.goalAdjustmentMinutes, 0);
    });

    test('같은 입력에는 항상 같은 점수', () {
      final h = sameDays(28, usual);
      const today = DailyHealth(sleepMinutes: 470, workoutMinutes: 10, steps: 9000, hrv: 40);
      final a = computeCondition(today: today, history: h).score;
      final b = computeCondition(today: today, history: h).score;
      expect(a, b);
    });

    test('가중치: 수면 0.5, 회복 0.3, 활동 0.2', () {
      // 수면 1.5배(100), 회복 평소(70), 운동·걸음 평소(70) → 0.5*100 + 0.3*70 + 0.2*70 = 85
      const today = DailyHealth(sleepMinutes: 600, workoutMinutes: 30, steps: 8000, hrv: 50);
      final r = computeCondition(today: today, history: sameDays(28, usual));
      expect(r.score, 85);
      expect(r.goalAdjustmentMinutes, 30);
      expect(r.sleepTrend, Trend.up);
    });

    test('워치가 없어 HRV가 없으면 수면 0.7, 활동 0.3', () {
      const noWatch = DailyHealth(sleepMinutes: 400, workoutMinutes: 30, steps: 8000);
      const today = DailyHealth(sleepMinutes: 200, workoutMinutes: 30, steps: 8000);
      // 수면 40점, 활동 70점 → 0.7*40 + 0.3*70 = 49
      final r = computeCondition(today: today, history: sameDays(28, noWatch));
      expect(r.score, 49);
      expect(r.recoveryTrend, isNull);
      expect(r.goalAdjustmentMinutes, -30);
      expect(r.summary, '평소보다 낮아요');
    });

    test('평소 기준은 최근 28일만 써요', () {
      const old = DailyHealth(sleepMinutes: 100, workoutMinutes: 30, steps: 8000, hrv: 50);
      final h = [...sameDays(10, old), ...sameDays(28, usual)];
      final r = computeCondition(today: usual, history: h);
      expect(r.score, 70);
    });

    test('운동 기록이 0인 사람은 운동을 빼고 걸음으로 활동을 봐요', () {
      const lazy = DailyHealth(sleepMinutes: 400, workoutMinutes: 0, steps: 8000, hrv: 50);
      final r = computeCondition(today: lazy, history: sameDays(28, lazy));
      expect(r.score, 70);
      expect(r.workoutTrend, isNull);
    });
  });
}
