import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// 휴대폰 안에만 두는 앱 데이터베이스(SQLite).
///
/// 표를 바꾸면 [schemaVersion]을 올리고 [migration]에 옮기는 방법을 적어요.
/// 바꾼 뒤에는 `dart run build_runner build`로 database.g.dart를 다시 만들어요.
@DriftDatabase(tables: [HealthDays, Settings, Subjects, Tasks, StudySessions])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  /// 백그라운드 작업도 같은 파일을 열어서, 한 프로세스 안에서는 연결 하나를 같이 써요.
  static QueryExecutor _open() =>
      driftDatabase(name: 'study_planner', native: const DriftNativeOptions(shareAcrossIsolates: true));

  /// 1: 건강 기록(3단계). 2: 설정, 과목, 할 일, 공부 기록(4단계). 3: 할 일의 캘린더 연결(5단계).
  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(settings);
        await m.createTable(subjects);
        await m.createTable(tasks);
        await m.createTable(studySessions);
      }
      if (from == 2) {
        await m.addColumn(tasks, tasks.linkedEventStart);
        await m.addColumn(tasks, tasks.linkedEventTitle);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

/// 건강앱에서 읽어 정리한 하루치 기록. 날마다 한 줄이에요.
@DataClassName('HealthDayRow')
class HealthDays extends Table {
  /// 날짜 'yyyy-mm-dd'.
  TextColumn get day => text()();
  RealColumn get sleepMinutes => real().nullable()();
  RealColumn get hrv => real().nullable()();
  TextColumn get stepsByHour => text().map(const HourListConverter()).nullable()();
  TextColumn get workoutByHour => text().map(const HourListConverter()).nullable()();

  /// 마지막으로 건강앱에서 읽은 시각. 이틀 뒤 0시 이후에 읽었으면 다 정해진 날이에요.
  DateTimeColumn get fetchedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {day};
}

/// 시험 이름, 시험 날짜, 포인트 색 같은 하나짜리 설정.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// 과목. 지운 과목도 공부 기록이 남아 있어서 [archived]로 숨기기만 해요.
@DataClassName('SubjectRow')
class Subjects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 20)();

  /// 과목 색 목록(SubjectPalettes.all)의 순서.
  IntColumn get paletteIndex => integer()();
  IntColumn get dailyGoalMinutes => integer()();
  IntColumn get sortOrder => integer()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// 할 일. 하루에 속하고, 시작 시각은 없어도 돼요.
@DataClassName('TaskRow')
class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get subjectId => text().references(Subjects, #id)();
  TextColumn get title => text().withLength(min: 1, max: 60)();

  /// 'yyyy-mm-dd'.
  TextColumn get day => text()();
  DateTimeColumn get start => dateTime().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();

  /// 캘린더 일정에 붙은 할 일이면 그 일정(회차) ID, 마지막으로 본 시작 시각, 제목.
  TextColumn get linkedEventId => text().nullable()();
  DateTimeColumn get linkedEventStart => dateTime().nullable()();
  TextColumn get linkedEventTitle => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// 타이머로 공부한 구간. [end]가 비어 있으면 지금 재고 있는 중이에요.
@DataClassName('SessionRow')
class StudySessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get subjectId => text().references(Subjects, #id)();
  TextColumn get taskId => text().nullable()();
  DateTimeColumn get start => dateTime()();
  DateTimeColumn get end => dateTime().nullable()();
}

/// 0~23시 값 24개를 JSON 글자로 저장해요.
class HourListConverter extends TypeConverter<List<double>, String> {
  const HourListConverter();

  @override
  List<double> fromSql(String fromDb) => [for (final v in jsonDecode(fromDb) as List) (v as num).toDouble()];

  @override
  String toSql(List<double> value) => jsonEncode(value);
}

String dayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

DateTime parseDayKey(String key) {
  final parts = key.split('-').map(int.parse).toList();
  return DateTime(parts[0], parts[1], parts[2]);
}
