import '../../domain/condition_score.dart';
import '../../domain/health_days.dart';
import 'health_source.dart';
import 'health_store.dart';

/// 건강앱에서 필요한 날만 읽어 저장하고, 홈에 쓸 묶음을 만들어요.
///
/// - 처음에는 오늘과 지난 28일을 한 번에 읽어요. Health Connect는 권한을 받은 날 기준
///   30일 전까지 읽을 수 있어서, 처음 연결한 날에도 평소 기준을 바로 만들 수 있어요.
/// - 그 뒤에는 아직 다 정해지지 않은 날(이틀 뒤 0시 전에 읽은 날)과 빠진 날만 다시 읽어요.
///   워치 기록이 늦게 넘어와도 이틀 안이면 반영돼요.
/// - 평소 기준에 쓰지 않는 오래된 요약(오늘 포함 29일보다 전)은 지워요.
class HealthSync {
  HealthSync({required this.source, required this.store});

  final HealthSource source;
  final HealthStore store;

  /// 저장된 기록만으로 만든 묶음. 앱을 열자마자 보여 주는 데 써요. 저장된 게 없으면 null.
  Future<HealthSnapshot?> cached(DateTime now) async {
    final days = _days(now);
    final stored = await store.load(days.first, days.last);
    if (stored.isEmpty) return null;
    return _snapshot(days, {for (final e in stored.entries) e.key: e.value.record}, now);
  }

  Future<HealthSnapshot> sync(DateTime now) async {
    final days = _days(now);
    final stored = await store.load(days.first, days.last);
    final records = {for (final e in stored.entries) e.key: e.value.record};

    final earliest = days.where((d) => _needsRead(d, stored[d])).firstOrNull;
    if (earliest != null) {
      final samples = await source.read(sleepWindowOf(earliest).start, now);
      final fresh = buildDayRecords(
        firstDay: earliest,
        days: _daysBetween(earliest, days.last) + 1,
        samples: samples,
        tracksWorkouts: records.values.any((r) => r.workoutMinutesByHour?.any((m) => m > 0) ?? false),
      );
      await store.save(fresh, now);
      for (final r in fresh) {
        records[r.day] = r;
      }
    }
    await store.deleteBefore(days.first);
    return _snapshot(days, records, now);
  }

  static bool _needsRead(DateTime day, StoredDay? stored) {
    if (stored == null) return true;
    final settled = DateTime(day.year, day.month, day.day + 2);
    return stored.fetchedAt.isBefore(settled);
  }

  /// 오늘을 포함한 [baselineDays]+1일, 오래된 날이 앞.
  static List<DateTime> _days(DateTime now) => [
    for (var i = baselineDays; i >= 0; i--) DateTime(now.year, now.month, now.day - i),
  ];

  static int _daysBetween(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  static HealthSnapshot _snapshot(List<DateTime> days, Map<DateTime, DayRecord> records, DateTime now) =>
      HealthSnapshot.fromRecords([for (final d in days) records[d] ?? DayRecord(day: d)], now);
}
