import 'baseline.dart';
import 'models.dart';

/// 평소와 똑같으면 70점이에요.
const neutralScore = 70.0;

/// 평소 대비 비율. 평소 값이 0이면 비교할 수 없어서 1(평소와 같음)로 봐요.
double ratioTo(num value, num baseline) =>
    baseline <= 0 ? 1.0 : value / baseline;

/// 비율을 0~100점으로 바꿔요. 1.0 → 70점, 10%p마다 10점씩 오르내려요.
double itemScore(double ratio) =>
    (neutralScore + 100 * (ratio - 1)).clamp(0, 100).toDouble();

/// 컨디션 계산 결과.
sealed class Condition {
  const Condition();
}

/// 점수(0~100).
class ConditionScore extends Condition {
  const ConditionScore(this.score);

  final int score;

  /// 진단처럼 들리지 않게, 평소와 비교한 사실만 말해요.
  String get headline {
    if (score >= 80) return '평소보다 좋아요';
    if (score >= 60) return '평소와 비슷해요';
    return '평소보다 낮아요';
  }
}

/// 기록이 7일보다 적어서 아직 점수를 내지 않는 상태.
class ConditionBuilding extends Condition {
  const ConditionBuilding(this.daysCollected);

  final int daysCollected;
  int get daysNeeded => minDaysForBaseline;
}

/// 개발 준비서의 컨디션 점수 초안을 그대로 옮긴 계산이에요.
///
/// - 각 항목을 평소 대비 비율로 바꿔 0~100점으로 맞춰요(평소와 같으면 70점).
/// - 가중치: 수면 0.5, 회복 0.3, 활동(운동+걸음) 0.2.
/// - 워치가 없어 HRV가 없으면 수면 0.7, 활동 0.3.
/// - 같은 입력에는 항상 같은 점수가 나와요.
Condition computeCondition({
  required DailyHealth today,
  required List<DailyHealth> history,
}) {
  final base = HealthBaseline.fromHistory(history);
  if (base == null) return ConditionBuilding(history.length);

  final sleep = itemScore(ratioTo(today.sleepMinutes, base.sleepMinutes));
  final activityRatio =
      (ratioTo(today.exerciseMinutes, base.exerciseMinutes) +
          ratioTo(today.steps, base.steps)) /
      2;
  final activity = itemScore(activityRatio);

  final double total;
  final todayHrv = today.hrv;
  final baseHrv = base.hrv;
  if (todayHrv != null && baseHrv != null) {
    final recovery = itemScore(ratioTo(todayHrv, baseHrv));
    total = 0.5 * sleep + 0.3 * recovery + 0.2 * activity;
  } else {
    total = 0.7 * sleep + 0.3 * activity;
  }
  return ConditionScore(total.round());
}

/// 점수가 80 이상이면 하루 목표 +30분, 50 미만이면 -30분을 제안해요.
/// 바꾸기 전에 항상 사용자에게 물어봐요(여기서는 제안 값만 계산).
int goalAdjustmentMinutes(int score) {
  if (score >= 80) return 30;
  if (score < 50) return -30;
  return 0;
}
