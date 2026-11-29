import 'models.dart';

/// 건강앱에서 읽은 기록 종류.
enum HealthKind { sleep, exercise, steps, hrv }

/// 건강앱 기록 하나(플랫폼과 무관한 모양).
class HealthRecord {
  const HealthRecord(this.kind, this.from, this.to, [this.value = 0]);

  final HealthKind kind;
  final DateTime from;
  final DateTime to;

  /// 걸음 수, HRV(ms). 수면·운동은 시간 길이를 쓰므로 0이어도 돼요.
  final double value;
}

/// 홈 화면에 쓰는 오늘 값과 지난 기록.
class HealthForHome {
  const HealthForHome({required this.today, required this.history});

  final DailyHealth today;

  /// 기록이 있는 지난날들(오래된 날부터, 최대 28일).
  final List<DailyHealth> history;
}

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
int _minuteOfDay(DateTime t) => t.hour * 60 + t.minute;

/// 건강앱 기록을 날짜별로 묶어요. 개발 준비서 "홈 타일별 데이터와 계산"의 규칙:
/// - 수면: 잠에서 깬 날(끝난 시각)에 넣어요. 오늘 값 = 어젯밤 수면.
/// - 운동: 시작한 날. 오늘 값 = 어제 운동 시간.
/// - 걸음: 오늘 값 = 지금까지 걸음. 지난날도 같은 시각까지만 세서 비교해요.
/// - HRV: 그날 평균. 오늘 기록이 없으면 어제 값.
/// 지난날 중 수면·걸음 기록이 하나도 없는 날은 평소 기준에서 빼요.
HealthForHome summarizeForHome(Iterable<HealthRecord> records, DateTime now) {
  final today = _day(now);
  final nowMinute = _minuteOfDay(now);

  final sleep = <DateTime, int>{};
  final exercise = <DateTime, int>{};
  final stepsSameTime = <DateTime, double>{};
  final hrvSum = <DateTime, double>{};
  final hrvCount = <DateTime, int>{};

  for (final r in records) {
    switch (r.kind) {
      case HealthKind.sleep:
        final d = _day(r.to);
        sleep[d] = (sleep[d] ?? 0) + r.to.difference(r.from).inMinutes;
      case HealthKind.exercise:
        final d = _day(r.from);
        exercise[d] = (exercise[d] ?? 0) + r.to.difference(r.from).inMinutes;
      case HealthKind.steps:
        if (_minuteOfDay(r.from) < nowMinute || _day(r.from) == today) {
          final d = _day(r.from);
          stepsSameTime[d] = (stepsSameTime[d] ?? 0) + r.value;
        }
      case HealthKind.hrv:
        final d = _day(r.from);
        hrvSum[d] = (hrvSum[d] ?? 0) + r.value;
        hrvCount[d] = (hrvCount[d] ?? 0) + 1;
    }
  }

  double? hrvOn(DateTime d) =>
      hrvCount[d] == null ? null : hrvSum[d]! / hrvCount[d]!;

  final history = <DailyHealth>[];
  for (var k = 28; k >= 1; k--) {
    final d = DateTime(today.year, today.month, today.day - k);
    final hasData = (sleep[d] ?? 0) > 0 || (stepsSameTime[d] ?? 0) > 0;
    if (!hasData) continue;
    final prev = DateTime(d.year, d.month, d.day - 1);
    history.add(
      DailyHealth(
        sleepMinutes: sleep[d] ?? 0,
        exerciseMinutes: exercise[prev] ?? 0,
        steps: (stepsSameTime[d] ?? 0).round(),
        hrv: hrvOn(d),
      ),
    );
  }

  final yesterday = DateTime(today.year, today.month, today.day - 1);
  return HealthForHome(
    today: DailyHealth(
      sleepMinutes: sleep[today] ?? 0,
      exerciseMinutes: exercise[yesterday] ?? 0,
      steps: (stepsSameTime[today] ?? 0).round(),
      hrv: hrvOn(today) ?? hrvOn(yesterday),
    ),
    history: history,
  );
}
