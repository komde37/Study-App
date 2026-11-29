import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// 과목. 색은 0xAARRGGBB 정수로 저장해요.
@DataClassName('SubjectRow')
class Subjects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get color => integer()();
  IntColumn get dailyGoalMinutes => integer().withDefault(const Constant(60))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// 하루의 할 일. [day]는 그날 자정, [startMinute]는 자정부터 센 분.
@DataClassName('TaskRow')
class Tasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get subjectId => text()();
  TextColumn get title => text()();
  DateTimeColumn get day => dateTime()();
  IntColumn get startMinute => integer()();
  IntColumn get durationMinutes => integer().withDefault(const Constant(60))();
  BoolColumn get done => boolean().withDefault(const Constant(false))();

  /// 첫 실행 때 넣은 예시 데이터면 true. 목표 화면에서 한 번에 지울 수 있어요.
  BoolColumn get isSample => boolean().withDefault(const Constant(false))();
}

/// 집중 타이머 기록 한 번.
@DataClassName('FocusSessionRow')
class FocusSessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get subjectId => text()();
  IntColumn get taskId => integer().nullable()();
  DateTimeColumn get start => dateTime()();
  IntColumn get minutes => integer()();
  BoolColumn get isSample => boolean().withDefault(const Constant(false))();
}

/// 시험일, 하루 목표 같은 설정 값.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Subjects, Tasks, FocusSessions, Settings])
class AppDatabase extends _$AppDatabase {
  /// [executor]를 넘기지 않으면 기기 안의 SQLite 파일을 써요. 테스트는 메모리 DB를 넘겨요.
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'suheom_planner'));

  @override
  int get schemaVersion => 1;
}
