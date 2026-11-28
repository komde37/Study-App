import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// 휴대폰 안에만 두는 앱 데이터베이스(SQLite).
///
/// 표를 바꾸면 [schemaVersion]을 올리고 [migration]에 옮기는 방법을 적어요.
/// 바꾼 뒤에는 `dart run build_runner build`로 database.g.dart를 다시 만들어요.
@DriftDatabase(tables: [HealthDays])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'study_planner'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(onCreate: (m) => m.createAll());
}

/// 건강앱에서 읽어 정리한 하루치 기록. 날마다 한 줄이에요.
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
