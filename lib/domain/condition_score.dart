import 'models.dart';

/// 컨디션 점수 계산(개발 준비서의 초안 규칙).
///
/// - 각 항목을 내 평소(최근 28일 평균) 대비 비율로 바꿔 0~100으로 맞춰요.
///   평소와 같으면 70점이에요.
/// - 가중치: 수면 0.5, 회복 0.3, 활동(운동+걸음) 0.2.
///   회복(HRV)이 없으면 수면 0.7, 활동 0.3.
/// - 기록이 7일보다 적으면 점수 대신 "기준 만드는 중"이에요.
///
/// AI가 아니라 이 코드가 계산해서, 같은 데이터에는 늘 같은 점수가 나와요.
const baselineDays = 28;
const minHistoryDays = 7;
const sameAsUsualScore = 70;
const trendBand = 0.10;

class Baseline {
  const Baseline({this.sleep, this.workout, this.steps, this.hrv});

  final double? sleep;
  final double? workout;
  final double? steps;
  final double? hrv;

  /// 최근 [baselineDays]일 평균. 값이 없는 날은 빼고 평균해요.
  /// 한 항목의 기록이 [minHistoryDays]일보다 적으면 그 항목은 기준이 없어요.
  factory Baseline.from(List<DailyHealth> history) {
    final recent = history.length > baselineDays ? history.sublist(history.length - baselineDays) : history;
    double? avg(double? Function(DailyHealth) pick) {
      final values = recent.map(pick).whereType<double>().toList();
      if (values.length < minHistoryDays) return null;
      return values.reduce((a, b) => a + b) / values.length;
    }

    return Baseline(
      sleep: avg((d) => d.sleepMinutes),
      workout: avg((d) => d.workoutMinutes),
      steps: avg((d) => d.steps),
      hrv: avg((d) => d.hrv),
    );
  }
}

class ConditionResult {
  const ConditionResult._({
    required this.score,
    required this.buildingBaseline,
    required this.sleepTrend,
    required this.workoutTrend,
    required this.stepsTrend,
    required this.recoveryTrend,
    required this.usual,
  });

  /// 0~100. 계산할 데이터가 없으면 null.
  final int? score;

  /// 기록이 7일보다 적어 아직 기준을 만드는 중인지.
  final bool buildingBaseline;

  final Trend? sleepTrend;
  final Trend? workoutTrend;
  final Trend? stepsTrend;
  final Trend? recoveryTrend;

  /// 내 평소(최근 28일 평균). 홈 건강 막대의 "평소" 선에 써요.
  final Baseline usual;

  /// 점수에 따른 하루 목표 조정 제안(분). 바꾸기 전에 항상 사용자에게 물어봐요.
  int get goalAdjustmentMinutes {
    final s = score;
    if (s == null) return 0;
    if (s >= 80) return 30;
    if (s < 50) return -30;
    return 0;
  }

  String get summary {
    final s = score;
    if (buildingBaseline) return '기준 만드는 중';
    if (s == null) return '데이터 없음';
    if (s >= 78) return '평소보다 좋아요';
    if (s >= 62) return '평소와 비슷해요';
    return '평소보다 낮아요';
  }
}

/// 한 항목의 점수. 평소 대비 비율 1.0 → 70점, 1.5 → 100점, 0.5 → 40점.
int? itemScore(double? today, double? usual) {
  if (today == null || usual == null || usual <= 0) return null;
  final ratio = today / usual;
  return (sameAsUsualScore + (ratio - 1) * 60).clamp(0, 100).round();
}

/// 평소보다 10% 넘게 많으면 up, 적으면 down.
Trend? trendOf(double? today, double? usual) {
  if (today == null || usual == null || usual <= 0) return null;
  final ratio = today / usual;
  if (ratio > 1 + trendBand) return Trend.up;
  if (ratio < 1 - trendBand) return Trend.down;
  return Trend.flat;
}

ConditionResult computeCondition({required DailyHealth today, required List<DailyHealth> history}) {
  final base = Baseline.from(history);
  final trends = (
    sleep: trendOf(today.sleepMinutes, base.sleep),
    workout: trendOf(today.workoutMinutes, base.workout),
    steps: trendOf(today.steps, base.steps),
    recovery: trendOf(today.hrv, base.hrv),
  );

  if (history.length < minHistoryDays) {
    return ConditionResult._(
      score: null,
      buildingBaseline: true,
      sleepTrend: trends.sleep,
      workoutTrend: trends.workout,
      stepsTrend: trends.steps,
      recoveryTrend: trends.recovery,
      usual: base,
    );
  }

  final sleep = itemScore(today.sleepMinutes, base.sleep);
  final recovery = itemScore(today.hrv, base.hrv);
  final activityParts = [
    itemScore(today.workoutMinutes, base.workout),
    itemScore(today.steps, base.steps),
  ].whereType<int>().toList();
  final activity = activityParts.isEmpty ? null : activityParts.reduce((a, b) => a + b) / activityParts.length;

  final parts = <(double, double?)>[
    if (recovery != null) ...[
      (0.5, sleep?.toDouble()),
      (0.3, recovery.toDouble()),
      (0.2, activity),
    ] else ...[
      (0.7, sleep?.toDouble()),
      (0.3, activity),
    ],
  ];
  // 값이 없는 항목은 빼고 남은 가중치로 다시 나눠요.
  final present = parts.where((p) => p.$2 != null).toList();
  int? score;
  if (present.isNotEmpty) {
    final weightSum = present.fold<double>(0, (s, p) => s + p.$1);
    final total = present.fold<double>(0, (s, p) => s + p.$1 * p.$2!);
    score = (total / weightSum).round();
  }

  return ConditionResult._(
    score: score,
    buildingBaseline: false,
    sleepTrend: trends.sleep,
    workoutTrend: trends.workout,
    stepsTrend: trends.steps,
    recoveryTrend: trends.recovery,
    usual: base,
  );
}
