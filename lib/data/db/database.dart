import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// 휴대폰 안에만 두는 앱 데이터베이스(SQLite).
///
/// 표를 바꾸면 [schemaVersion]을 올리고 [migration]에 옮기는 방법을 적어요.
/// 바꾼 뒤에는 `dart run build_runner build`로 database.g.dart를 다시 만들어요.
@DriftDatabase(tables: [HealthDays, Settings, Subjects, Tasks, StudySessions, Tombstones, Notes])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  /// 백그라운드 작업도 같은 파일을 열어서, 한 프로세스 안에서는 연결 하나를 같이 써요.
  static QueryExecutor _open() =>
      driftDatabase(name: 'study_planner', native: const DriftNativeOptions(shareAcrossIsolates: true));

  /// 1: 건강 기록(3단계). 2: 설정, 과목, 할 일, 공부 기록(4단계). 3: 할 일의 캘린더 연결(5단계).
  /// 4: 계정 동기화(2차) — 고친 시각, 올릴 것 표시, 타이머 기록 전역 ID, 지움 표시 표.
  /// 5: 연기한 할 일의 처음 날, 빠른 기록 표(일정 · 메모 · 생각 · 하루 회고).
  /// 6: 할 일과 타이머 기록의 분류(옛 과목)를 고르지 않아도 돼요(범용 일정 앱, 3차).
  /// 7: 할 일의 상태(보류 · 제외 · 이번 주). 회고에서 남은 일을 다시 잡기 · 보류 · 제외로 정하고,
  /// 날을 정하지 않은 이번 주 할 일을 적어요(불렛저널, 3차).
  @override
  int get schemaVersion => 7;

  /// 타이머 기록 전역 ID는 두 폰에서 겹치면 안 돼요.
  static const _sessionUidIndex = 'CREATE UNIQUE INDEX IF NOT EXISTS study_sessions_uid ON study_sessions (uid)';

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await customStatement(_sessionUidIndex);
    },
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
      if (from >= 2 && from < 4) {
        // 1판에서 올 때는 위에서 4판 모양으로 표를 새로 만들어서 열이 이미 있어요.
        await m.addColumn(settings, settings.updatedAt);
        await m.addColumn(settings, settings.dirty);
        await m.addColumn(subjects, subjects.updatedAt);
        await m.addColumn(subjects, subjects.dirty);
        await m.addColumn(tasks, tasks.updatedAt);
        await m.addColumn(tasks, tasks.dirty);
        await m.addColumn(studySessions, studySessions.uid);
        await m.addColumn(studySessions, studySessions.updatedAt);
        await m.addColumn(studySessions, studySessions.dirty);
        // 이미 있던 타이머 기록에도 겹치지 않는 전역 ID를 줘요.
        await customStatement("UPDATE study_sessions SET uid = lower(hex(randomblob(10))) WHERE uid = ''");
      }
      if (from < 4) {
        await m.createTable(tombstones);
        await customStatement(_sessionUidIndex);
      }
      if (from >= 2 && from < 5) {
        await m.addColumn(tasks, tasks.movedFrom);
      }
      if (from < 5) {
        await m.createTable(notes);
      }
      if (from >= 2 && from < 6) {
        // 열의 NOT NULL은 SQLite에서 바로 못 바꿔서, 새 모양 표를 만들어 기록을 옮겨 담아요.
        // 새 모양에는 7판의 상태 열도 있어서 함께 만들어요(예전 기록은 비어 있음 = 진행 중).
        await m.alterTable(TableMigration(tasks, newColumns: [tasks.state]));
        await m.alterTable(TableMigration(studySessions));
        // 표를 새로 만들면 직접 만든 색인은 없어져서 다시 만들어요.
        await customStatement(_sessionUidIndex);
      }
      if (from == 6) {
        await m.addColumn(tasks, tasks.state);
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

/// 다가오는 날(D-day), 포인트 색 같은 하나짜리 설정. 키 이름(exam.*)은 예전 그대로예요.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {key};
}

/// 분류(예전 이름: 과목). 지운 분류도 타이머 기록이 남아 있어서 [archived]로 숨기기만 해요.
@DataClassName('SubjectRow')
class Subjects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 20)();

  /// 과목 색 목록(SubjectPalettes.all)의 순서.
  IntColumn get paletteIndex => integer()();
  IntColumn get dailyGoalMinutes => integer()();
  IntColumn get sortOrder => integer()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// 할 일. 하루에 속하고, 시작 시각과 분류는 없어도 돼요.
@DataClassName('TaskRow')
class Tasks extends Table {
  TextColumn get id => text()();

  /// 분류(옛 과목). 고르지 않았으면 비어 있어요.
  TextColumn get subjectId => text().nullable().references(Subjects, #id)();
  TextColumn get title => text().withLength(min: 1, max: 60)();

  /// 'yyyy-mm-dd'.
  TextColumn get day => text()();
  DateTimeColumn get start => dateTime().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();

  /// 캘린더 일정에 붙은 할 일이면 그 일정(회차) ID, 마지막으로 본 시작 시각, 제목.
  TextColumn get linkedEventId => text().nullable()();
  DateTimeColumn get linkedEventStart => dateTime().nullable()();
  TextColumn get linkedEventTitle => text().nullable()();

  /// 연기해서 다른 날로 옮긴 할 일이면 처음 날 'yyyy-mm-dd'.
  TextColumn get movedFrom => text().nullable()();

  /// 'hold'(보류: 날짜 없이 보류함에) · 'drop'(제외: 하지 않기로, 기록만 남겨요) ·
  /// 'week'(이번 주 할 일: 날을 정하지 않은 그 주의 일, day는 그 주 월요일). 비어 있으면 진행 중이에요.
  TextColumn get state => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// 타이머로 잰 구간. [end]가 비어 있으면 지금 재고 있는 중이에요.
@DataClassName('SessionRow')
class StudySessions extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// 분류(옛 과목). 분류 없는 할 일로 쟀으면 비어 있어요.
  TextColumn get subjectId => text().nullable().references(Subjects, #id)();
  TextColumn get taskId => text().nullable()();
  DateTimeColumn get start => dateTime()();
  DateTimeColumn get end => dateTime().nullable()();

  /// 폰마다 [id]가 겹칠 수 있어서, 서버와 다른 폰에는 이 ID로 알려요.
  TextColumn get uid => text().withDefault(const Constant(''))();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();
}

/// 빠른 기록: 앱에서 적은 일정(고정 약속), 메모, 생각, 하루 회고. 할 일은 [Tasks]에 있어요.
@DataClassName('NoteRow')
class Notes extends Table {
  TextColumn get id => text()();

  /// 'yyyy-mm-dd'.
  TextColumn get day => text()();

  /// 'event', 'note', 'idea', 'review'.
  TextColumn get kind => text()();
  TextColumn get body => text().withLength(min: 1, max: 200)();

  /// 일정의 시작과 끝. 메모·생각·회고는 비어 있어요.
  DateTimeColumn get start => dateTime().nullable()();
  DateTimeColumn get end => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// 지운 할 일, 타이머 기록, 빠른 기록. 서버에 "지움 표시"로 올린 뒤 지워요.
@DataClassName('TombstoneRow')
class Tombstones extends Table {
  /// 서버 표 이름: 'tasks', 'study_sessions', 'notes'.
  TextColumn get kind => text()();

  /// 할 일 ID, 타이머 기록은 전역 ID([StudySessions.uid]).
  TextColumn get id => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {kind, id};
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
