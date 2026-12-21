import 'condition_score.dart';
import 'models.dart';

/// 건강앱에서 읽은 기록 한 조각.
///
/// 건강 패키지의 형식과 떨어뜨려 둬서, 하루 요약 계산을 휴대폰 없이 테스트할 수 있어요.
enum SampleKind {
  /// 잠든 시간(얕은 잠, 깊은 잠, 렘, 단계 구분 없는 잠).
  asleep,

  /// 단계 없이 "잠자리에 있던 시간"만 있는 기록. 그날 [asleep] 기록이 없을 때만 써요.
  inBed,

  /// 운동 기록. 시작부터 끝까지를 운동 시간으로 봐요.
  workout,

  /// 심박 변이(ms). iOS는 SDNN, 안드로이드는 RMSSD.
  hrv,

  /// 한 시간 동안의 걸음 수 합계. 건강앱이 여러 기기의 중복을 이미 걸러 준 값이에요.
  steps,
}

class HealthSample {
  const HealthSample(this.kind, this.start, this.end, [this.value = 0, this.source = '']);

  final SampleKind kind;
  final DateTime start;
  final DateTime end;
  final double value;

  /// 기록을 쓴 앱. 안드로이드는 패키지 이름이고, 시간별 걸음 합계는 여러 앱이 ", "로 이어져요. 모르면 빈 글자.
  final String source;

  @override
  String toString() => 'HealthSample($kind, $start–$end, $value, $source)';
}

/// 하루치 기록.
///
/// 걸음과 운동은 시간대별로 들고 있어서 "평소 이 시간까지"와 비교할 수 있어요.
/// 오후 2시에 오늘 걸음을 하루 전체 평균과 비교하면 늘 적게 나오기 때문이에요.
class DayRecord {
  const DayRecord({required this.day, this.sleepMinutes, this.hrv, this.stepsByHour, this.workoutMinutesByHour});

  /// 그날 0시.
  final DateTime day;

  /// 그날 아침에 끝난 밤잠과 그날 낮잠(전날 18시부터 그날 18시까지).
  final double? sleepMinutes;

  /// 같은 구간의 심박 변이 평균.
  final double? hrv;

  /// 0~23시 걸음 수. 그날 걸음 기록이 하나도 없으면 null.
  final List<double>? stepsByHour;

  /// 0~23시 운동한 분. 운동 기록을 쓰는 사람이 아니면 null.
  final List<double>? workoutMinutesByHour;

  /// 운동 0분만 있는 날은 기록이 없는 날로 봐요. 앱을 깔기 전 날들이 평소 기준을 끌어내리지 않게요.
  bool get hasAnyData =>
      sleepMinutes != null || hrv != null || stepsByHour != null || (workoutMinutesByHour?.any((m) => m > 0) ?? false);

  /// 자정부터 [minuteOfDay]분까지의 활동만 센 요약. 수면과 회복은 그대로예요.
  DailyHealth upTo(int minuteOfDay) => DailyHealth(
    sleepMinutes: sleepMinutes,
    hrv: hrv,
    steps: _sumUpTo(stepsByHour, minuteOfDay),
    workoutMinutes: _sumUpTo(workoutMinutesByHour, minuteOfDay),
  );

  /// 하루 전체.
  DailyHealth get whole => upTo(24 * 60);

  static double? _sumUpTo(List<double>? byHour, int minuteOfDay) {
    if (byHour == null) return null;
    final m = minuteOfDay.clamp(0, 24 * 60);
    final fullHours = m ~/ 60;
    var total = 0.0;
    for (var h = 0; h < fullHours; h++) {
      total += byHour[h];
    }
    // 걸치는 시간은 지난 만큼만 비율로 넣어요.
    if (fullHours < 24) total += byHour[fullHours] * (m % 60) / 60;
    return total;
  }
}

/// 수면 구간: 전날 18시부터 그날 18시까지. 밤잠은 깨어난 날에 들어가요.
({DateTime start, DateTime end}) sleepWindowOf(DateTime day) =>
    (start: DateTime(day.year, day.month, day.day - 1, 18), end: DateTime(day.year, day.month, day.day, 18));

/// [firstDay]부터 [days]일 동안 날마다 기록을 묶어요. 오래된 날이 앞이에요.
///
/// [tracksWorkouts]는 운동 기록을 쓰는 사람인지예요. 최근 며칠만 다시 읽을 때 그 사이에
/// 운동이 없어도 0분으로 적도록 저장된 기록을 보고 알려 줘요. 없으면 [samples]로 판단해요.
List<DayRecord> buildDayRecords({
  required DateTime firstDay,
  required int days,
  required List<HealthSample> samples,
  bool tracksWorkouts = false,
}) {
  List<HealthSample> of(SampleKind k) => samples.where((s) => s.kind == k).toList();
  final asleep = of(SampleKind.asleep);
  final inBed = of(SampleKind.inBed);
  final hrv = of(SampleKind.hrv);
  final steps = of(SampleKind.steps);
  final workouts = _union(of(SampleKind.workout));
  final tracks = tracksWorkouts || workouts.isNotEmpty;

  return [
    for (var i = 0; i < days; i++)
      _buildDay(
        DateTime(firstDay.year, firstDay.month, firstDay.day + i),
        asleep: asleep,
        inBed: inBed,
        hrv: hrv,
        steps: steps,
        workouts: tracks ? workouts : null,
      ),
  ];
}

DayRecord _buildDay(
  DateTime day, {
  required List<HealthSample> asleep,
  required List<HealthSample> inBed,
  required List<HealthSample> hrv,
  required List<HealthSample> steps,
  required List<_Span>? workouts,
}) {
  final window = sleepWindowOf(day);
  final nextDay = DateTime(day.year, day.month, day.day + 1);

  double? sleep = _coveredMinutes(asleep, window.start, window.end);
  if (sleep == 0) sleep = _coveredMinutes(inBed, window.start, window.end);
  if (sleep == 0) sleep = null;

  final hrvValues = [
    for (final s in hrv)
      if (!s.start.isBefore(window.start) && s.start.isBefore(window.end)) s.value,
  ];

  List<double>? stepsByHour;
  for (final s in steps) {
    if (s.start.isBefore(day) || !s.start.isBefore(nextDay)) continue;
    (stepsByHour ??= List.filled(24, 0.0))[s.start.hour] += s.value;
  }

  List<double>? workoutByHour;
  if (workouts != null) {
    workoutByHour = List.filled(24, 0.0);
    for (var h = 0; h < 24; h++) {
      final from = DateTime(day.year, day.month, day.day, h);
      final to = DateTime(day.year, day.month, day.day, h + 1);
      for (final w in workouts) {
        workoutByHour[h] += w.overlapMinutes(from, to);
      }
    }
  }

  return DayRecord(
    day: day,
    sleepMinutes: sleep,
    hrv: hrvValues.isEmpty ? null : hrvValues.reduce((a, b) => a + b) / hrvValues.length,
    stepsByHour: stepsByHour,
    workoutMinutesByHour: workoutByHour,
  );
}

class _Span {
  _Span(this.start, this.end);
  DateTime start;
  DateTime end;

  double overlapMinutes(DateTime from, DateTime to) {
    final s = start.isAfter(from) ? start : from;
    final e = end.isBefore(to) ? end : to;
    if (!e.isAfter(s)) return 0;
    return e.difference(s).inSeconds / 60;
  }
}

/// 겹치는 기록을 하나로 합쳐요. 폰과 워치가 같은 잠을 따로 적어도 한 번만 세요.
List<_Span> _union(List<HealthSample> samples) {
  final spans = [
    for (final s in samples)
      if (s.end.isAfter(s.start)) _Span(s.start, s.end),
  ]..sort((a, b) => a.start.compareTo(b.start));
  final merged = <_Span>[];
  for (final s in spans) {
    if (merged.isNotEmpty && !s.start.isAfter(merged.last.end)) {
      if (s.end.isAfter(merged.last.end)) merged.last.end = s.end;
    } else {
      merged.add(_Span(s.start, s.end));
    }
  }
  return merged;
}

double _coveredMinutes(List<HealthSample> samples, DateTime from, DateTime to) =>
    _union(samples).fold(0.0, (sum, s) => sum + s.overlapMinutes(from, to));

/// 홈 화면이 쓰는 건강 묶음: 오늘 값과 비교할 지난 날들.
class HealthSnapshot {
  const HealthSnapshot({required this.today, required this.history});

  /// [records]의 마지막 날이 오늘이에요(개발 준비서의 타일 표 기준).
  ///
  /// - 수면과 회복은 어젯밤 값이에요.
  /// - 걸음은 오늘 지금까지의 값을, 지난 날들의 같은 시각까지 값과 비교해요.
  /// - 운동은 어제 하루 운동을, 지난 날들의 하루 운동과 비교해요.
  ///   오늘 운동은 하루가 끝나야 정해지고, 어제 운동이 오늘 컨디션에 영향을 주기 때문이에요.
  /// - 기록이 하나도 없는 날은 기준에서 빼요.
  factory HealthSnapshot.fromRecords(List<DayRecord> records, DateTime now) {
    if (records.isEmpty) return const HealthSnapshot(today: DailyHealth(), history: []);
    final minute = now.hour * 60 + now.minute;
    final last = records.last;
    final yesterday = records.length >= 2 ? records[records.length - 2] : null;
    DailyHealth comparable(DayRecord r, {required double? workout}) =>
        DailyHealth(sleepMinutes: r.sleepMinutes, hrv: r.hrv, steps: r.upTo(minute).steps, workoutMinutes: workout);
    return HealthSnapshot(
      today: DailyHealth(
        sleepMinutes: last.sleepMinutes,
        hrv: last.hrv,
        steps: last.whole.steps,
        workoutMinutes: yesterday?.whole.workoutMinutes,
      ),
      history: [
        for (final r in records.sublist(0, records.length - 1))
          if (r.hasAnyData) comparable(r, workout: r.whole.workoutMinutes),
      ],
    );
  }

  final DailyHealth today;
  final List<DailyHealth> history;

  ConditionResult get condition => computeCondition(today: today, history: history);
}
