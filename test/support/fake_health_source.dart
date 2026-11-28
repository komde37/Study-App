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
  Object? readError;

  int requestCount = 0;
  int installCount = 0;
  final reads = <(DateTime, DateTime)>[];

  @override
  Future<HealthAccess> access() async => state;

  @override
  Future<HealthAccess> requestAccess() async {
    requestCount++;
    state = afterRequest;
    return state;
  }

  @override
  Future<void> openInstall() async => installCount++;

  @override
  Future<List<HealthSample>> read(DateTime start, DateTime end) async {
    reads.add((start, end));
    final error = readError;
    if (error != null) throw error;
    return [
      for (final s in samples)
        if (s.end.isAfter(start) && s.start.isBefore(end)) s,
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
