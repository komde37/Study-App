import 'models.dart';

/// 평소 기준은 최근 28일 평균이에요.
const baselineDays = 28;

/// 기록이 7일보다 적으면 기준을 만들지 않아요("기준 만드는 중").
const minDaysForBaseline = 7;

/// 평소보다 10% 넘게 많거나 적을 때만 화살표를 바꿔요.
const trendThreshold = 0.10;

/// [value]를 평소 [baseline]과 비교해요. 10% 넘게 많으면 up, 10% 넘게 적으면 down.
Trend compareToBaseline(num value, num baseline) {
  if (baseline <= 0) return value > 0 ? Trend.up : Trend.flat;
  final ratio = value / baseline;
  if (ratio > 1 + trendThreshold) return Trend.up;
  if (ratio < 1 - trendThreshold) return Trend.down;
  return Trend.flat;
}

/// 내 평소 기준값(최근 28일 평균).
class HealthBaseline {
  const HealthBaseline({
    required this.sleepMinutes,
    required this.exerciseMinutes,
    required this.steps,
    required this.hrv,
    required this.days,
  });

  final double sleepMinutes;
  final double exerciseMinutes;
  final double steps;

  /// HRV 기록이 7일보다 적으면 null이에요.
  final double? hrv;

  /// 기준을 만든 날 수.
  final int days;

  /// [history]는 오래된 날부터 최근 날 순서예요. 최근 28일만 써요.
  /// 기록이 7일보다 적으면 null을 돌려줘요.
  static HealthBaseline? fromHistory(List<DailyHealth> history) {
    final recent = history.length > baselineDays
        ? history.sublist(history.length - baselineDays)
        : history;
    if (recent.length < minDaysForBaseline) return null;

    double avg(Iterable<num> values) {
      var sum = 0.0;
      var count = 0;
      for (final v in values) {
        sum += v;
        count++;
      }
      return sum / count;
    }

    final hrvs = recent.map((d) => d.hrv).whereType<double>().toList();
    return HealthBaseline(
      sleepMinutes: avg(recent.map((d) => d.sleepMinutes)),
      exerciseMinutes: avg(recent.map((d) => d.exerciseMinutes)),
      steps: avg(recent.map((d) => d.steps)),
      hrv: hrvs.length >= minDaysForBaseline ? avg(hrvs) : null,
      days: recent.length,
    );
  }
}
