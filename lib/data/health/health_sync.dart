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
/// - 기록이 하나도 없던 날은 [emptyRecheck]마다 다시 읽어요. 연결한 뒤에 삼성 헬스 동기화를 켜서
///   지난 기록이 나중에 Health Connect로 넘어와도 들어와요.
/// - 허용한 항목이 바뀌면(나중에 수면을 허용하는 등) 처음부터 다시 읽어요.
/// - 저장된 날 어디에도 없던 항목이 새로 읽히면(걸음만 넘어오다가 수면도 넘어오는 등) 처음부터 다시 읽어요.
///   그 항목의 지난 기록도 같이 넘어왔을 수 있어요.
/// - 평소 기준에 쓰지 않는 오래된 요약(오늘 포함 29일보다 전)은 지워요.
class HealthSync {
  HealthSync({required this.source, required this.store});

  final HealthSource source;
  final HealthStore store;

  /// 기록이 하나도 없던 날을 다시 읽는 간격.
  static const emptyRecheck = Duration(hours: 1);

  /// 저장된 기록만으로 만든 묶음. 앱을 열자마자 보여 주는 데 써요. 저장된 게 없으면 null.
  Future<HealthSnapshot?> cached(DateTime now) async {
    final days = _days(now);
    final stored = await store.load(days.first, days.last);
    if (stored.isEmpty) return null;
    return _snapshot(days, {for (final e in stored.entries) e.key: e.value.record}, now);
  }

  Future<HealthSnapshot> sync(DateTime now) async => (await _sync(now, fromStart: false)).snapshot;

  /// 건강 탭의 "연결 확인". 오늘 포함 29일을 처음부터 다시 읽고, 무엇이 넘어왔는지 알려 줘요.
  Future<HealthCheck> check(DateTime now) async {
    final r = await _sync(now, fromStart: true);
    final sources = {for (final item in HealthItem.values) item: <String>{}};
    for (final s in r.samples) {
      for (final app in s.source.split(',')) {
        if (app.trim().isNotEmpty) sources[healthItemOf(s.kind)]!.add(app.trim());
      }
    }
    return HealthCheck(
      granted: r.granted,
      daysWithData: {for (final item in HealthItem.values) item: r.fresh.where((d) => _has(d, item)).length},
      sources: sources,
      dayCount: r.fresh.length,
      readAt: now,
      snapshot: r.snapshot,
    );
  }

  Future<({HealthSnapshot snapshot, Set<HealthItem>? granted, List<HealthSample> samples, List<DayRecord> fresh})>
  _sync(DateTime now, {required bool fromStart}) async {
    final days = _days(now);
    final granted = await source.grantedItems();
    final grantKey = granted == null ? null : (granted.map((i) => i.name).toList()..sort()).join(',');
    final grantsChanged = grantKey != null && grantKey != await store.loadGrants();
    final stored = await store.load(days.first, days.last);
    final records = {for (final e in stored.entries) e.key: e.value.record};

    var samples = const <HealthSample>[];
    var fresh = const <DayRecord>[];
    Future<void> readFrom(DateTime earliest) async {
      samples = await source.read(sleepWindowOf(earliest).start, now);
      fresh = buildDayRecords(
        firstDay: earliest,
        days: _daysBetween(earliest, days.last) + 1,
        samples: samples,
        // 처음부터 읽을 때는 읽은 기록만 봐요. 운동 권한을 끊었으면 운동 칸을 비워요.
        tracksWorkouts:
            earliest != days.first && records.values.any((r) => r.workoutMinutesByHour?.any((m) => m > 0) ?? false),
      );
    }

    final earliest = fromStart || grantsChanged
        ? days.first
        : days.where((d) => _needsRead(d, stored[d], now)).firstOrNull;
    if (earliest != null) {
      await readFrom(earliest);
      final appeared = HealthItem.values.any(
        (item) => !records.values.any((r) => _has(r, item)) && fresh.any((r) => _has(r, item)),
      );
      if (appeared && earliest != days.first) await readFrom(days.first);
      await store.save(fresh, now);
      for (final r in fresh) {
        records[r.day] = r;
      }
    }
    // 다 읽은 다음에 적어요. 읽다가 실패하면 다음에 다시 처음부터 읽어요.
    if (grantsChanged) await store.saveGrants(grantKey);
    await store.deleteBefore(days.first);
    return (snapshot: _snapshot(days, records, now), granted: granted, samples: samples, fresh: fresh);
  }

  static bool _has(DayRecord d, HealthItem item) => switch (item) {
    HealthItem.sleep => d.sleepMinutes != null,
    HealthItem.workout => d.workoutMinutesByHour?.any((m) => m > 0) ?? false,
    HealthItem.steps => d.stepsByHour != null,
    HealthItem.hrv => d.hrv != null,
  };

  static bool _needsRead(DateTime day, StoredDay? stored, DateTime now) {
    if (stored == null) return true;
    final settled = DateTime(day.year, day.month, day.day + 2);
    if (stored.fetchedAt.isBefore(settled)) return true;
    return !stored.record.hasAnyData && !now.isBefore(stored.fetchedAt.add(emptyRecheck));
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

/// 건강 탭 "연결 확인"의 결과: 무엇을 허용했고, 건강앱에 무엇이 있었는지.
class HealthCheck {
  const HealthCheck({
    required this.granted,
    required this.daysWithData,
    required this.sources,
    required this.dayCount,
    required this.readAt,
    required this.snapshot,
  });

  /// 읽기를 허용한 항목. iOS는 알려 주지 않아서 null이에요.
  final Set<HealthItem>? granted;

  /// 항목마다 기록이 있는 날 수([dayCount]일 중).
  final Map<HealthItem, int> daysWithData;

  /// 항목마다 기록을 쓴 앱(안드로이드는 패키지 이름).
  final Map<HealthItem, Set<String>> sources;

  /// 읽은 날 수(오늘 포함).
  final int dayCount;

  final DateTime readAt;

  /// 다시 읽은 기록으로 만든 묶음.
  final HealthSnapshot snapshot;

  bool isGranted(HealthItem item) => granted?.contains(item) ?? true;

  /// 허용하지 않은 항목. iOS는 알 수 없어서 늘 비어 있어요.
  List<HealthItem> get missing => [
    for (final item in HealthItem.values)
      if (!isGranted(item)) item,
  ];

  /// 허용한 항목 중 하나라도 기록이 있는지.
  bool get anyData => HealthItem.values.any((item) => isGranted(item) && daysWithData[item]! > 0);
}
