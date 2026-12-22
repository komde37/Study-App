import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/health/health_store.dart';
import 'package:study_planner/data/health/health_sync.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/domain/health_days.dart';
import 'package:study_planner/data/calendar/calendar_source.dart';

import 'fake_calendar.dart';

export 'fake_calendar.dart';

/// 휴대폰 없이 건강앱 흐름을 확인하는 가짜.
class FakeHealthSource implements HealthSource {
  FakeHealthSource({
    this.state = HealthAccess.needsPermission,
    this.afterRequest = HealthAccess.granted,
    List<HealthSample>? samples,
  }) : samples = samples ?? [];

  HealthAccess state;
  HealthAccess afterRequest;
  List<HealthSample> samples;

  /// 허용한 항목. 연결돼 있을 때만 뜻이 있어요. null이면 iOS처럼 알 수 없어요.
  /// 허용하지 않은 항목의 기록은 Health Connect처럼 읽어도 나오지 않아요.
  Set<HealthItem>? granted = HealthItem.values.toSet();

  /// [requestAccess] 뒤에 허용될 항목. null이면 [granted]를 그대로 둬요.
  Set<HealthItem>? grantedAfterRequest;
  Object? readError;

  int requestCount = 0;
  int installCount = 0;
  final reads = <(DateTime, DateTime)>[];

  @override
  Future<HealthAccess> access() async => state;

  @override
  Future<Set<HealthItem>?> grantedItems() async {
    final g = granted;
    if (g == null) return null;
    return state == HealthAccess.granted ? {...g} : const {};
  }

  @override
  Future<HealthAccess> requestAccess() async {
    requestCount++;
    state = afterRequest;
    granted = grantedAfterRequest ?? granted;
    return state;
  }

  @override
  Future<void> openInstall() async => installCount++;

  int disconnectCount = 0;

  @override
  Future<bool> disconnect() async {
    disconnectCount++;
    state = HealthAccess.needsPermission;
    return true;
  }

  @override
  Future<List<HealthSample>> read(DateTime start, DateTime end) async {
    reads.add((start, end));
    final error = readError;
    if (error != null) throw error;
    final g = granted;
    return [
      for (final s in samples)
        if (s.end.isAfter(start) && s.start.isBefore(end) && (g == null || g.contains(healthItemOf(s.kind)))) s,
    ];
  }
}

/// [days]일 동안 매일 같은 생활: 23시~6시 10분 잠(7시간 10분), 7시 HRV 52,
/// 8~19시 시간마다 걸음 500, 19시~19시 35분 운동.
List<HealthSample> steadyLife({required DateTime lastDay, int days = 29}) {
  final out = <HealthSample>[];
  for (var i = days - 1; i >= 0; i--) {
    final d = DateTime(lastDay.year, lastDay.month, lastDay.day - i);
    DateTime at(int h, [int m = 0]) => DateTime(d.year, d.month, d.day, h, m);
    out
      ..add(HealthSample(SampleKind.asleep, at(-1), at(6, 10)))
      ..add(HealthSample(SampleKind.hrv, at(7), at(7), 52))
      ..add(HealthSample(SampleKind.workout, at(19), at(19, 35)));
    for (var h = 8; h < 20; h++) {
      out.add(HealthSample(SampleKind.steps, at(h), at(h + 1), 500));
    }
  }
  return out;
}

/// 평소처럼 살다가 어젯밤만 [sleepMinutes] 자고 아침 HRV가 [hrv]인 기록.
List<HealthSample> lastNight(DateTime today, {required int sleepMinutes, required double hrv}) {
  bool onToday(HealthSample s) => s.end.year == today.year && s.end.month == today.month && s.end.day == today.day;
  final bed = DateTime(today.year, today.month, today.day - 1, 23);
  return [
    for (final s in steadyLife(lastDay: today))
      if (!((s.kind == SampleKind.asleep || s.kind == SampleKind.hrv) && onToday(s))) s,
    HealthSample(SampleKind.asleep, bed, bed.add(Duration(minutes: sleepMinutes))),
    HealthSample(
      SampleKind.hrv,
      DateTime(today.year, today.month, today.day, 7),
      DateTime(today.year, today.month, today.day, 7),
      hrv,
    ),
  ];
}

/// 메모리 안 데이터베이스. 테스트가 끝나면 사라져요.
AppDatabase memoryDb() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

HealthSync syncWith(FakeHealthSource source, [AppDatabase? db]) =>
    HealthSync(source: source, store: HealthStore(db ?? memoryDb()));

/// 메모리 데이터베이스 하나로 건강, 공부, 캘린더, 알림을 같이 쓰는 컨트롤러.
HomeController controllerWith(
  FakeHealthSource source, {
  required DateTime Function() clock,
  AppDatabase? db,
  FakeCalendarSource? calendar,
  FakeReminders? reminders,
}) {
  final d = db ?? memoryDb();
  return HomeController(
    health: syncWith(source, d),
    study: StudyRepository(d),
    calendar: calendar ?? FakeCalendarSource(state: CalendarAccess.notAsked),
    reminders: reminders ?? FakeReminders(),
    clock: clock,
  );
}
