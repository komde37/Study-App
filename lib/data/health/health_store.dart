import 'package:drift/drift.dart';

import '../../domain/health_days.dart';
import '../db/database.dart';

/// 저장해 둔 하루 기록과, 그 기록을 건강앱에서 읽은 시각.
class StoredDay {
  const StoredDay(this.record, this.fetchedAt);
  final DayRecord record;
  final DateTime fetchedAt;
}

/// 하루 기록을 휴대폰 안 데이터베이스에 저장하고 꺼내요.
class HealthStore {
  HealthStore(this._db);
  final AppDatabase _db;

  Future<Map<DateTime, StoredDay>> load(DateTime firstDay, DateTime lastDay) async {
    final query = _db.select(_db.healthDays)..where((t) => t.day.isBetweenValues(dayKey(firstDay), dayKey(lastDay)));
    final rows = await query.get();
    return {
      for (final r in rows)
        parseDayKey(r.day): StoredDay(
          DayRecord(
            day: parseDayKey(r.day),
            sleepMinutes: r.sleepMinutes,
            hrv: r.hrv,
            stepsByHour: r.stepsByHour,
            workoutMinutesByHour: r.workoutByHour,
          ),
          r.fetchedAt,
        ),
    };
  }

  Future<void> save(Iterable<DayRecord> records, DateTime fetchedAt) => _db.batch((b) {
    b.insertAllOnConflictUpdate(_db.healthDays, [
      for (final r in records)
        HealthDaysCompanion.insert(
          day: dayKey(r.day),
          sleepMinutes: Value(r.sleepMinutes),
          hrv: Value(r.hrv),
          stepsByHour: Value(r.stepsByHour),
          workoutByHour: Value(r.workoutMinutesByHour),
          fetchedAt: fetchedAt,
        ),
    ]);
  });

  /// [day]보다 오래된 요약을 지워요. 평소 기준에 쓰는 날만 남겨요.
  Future<void> deleteBefore(DateTime day) =>
      (_db.delete(_db.healthDays)..where((t) => t.day.isSmallerThanValue(dayKey(day)))).go();

  static const _grantsKey = 'health.grants';

  /// 마지막으로 처음부터 다 읽었을 때 허용돼 있던 항목. 이 폰에만 두고 서버로 올리지 않아요.
  Future<String?> loadGrants() async =>
      (await (_db.select(_db.settings)..where((t) => t.key.equals(_grantsKey))).getSingleOrNull())?.value;

  Future<void> saveGrants(String value) => _db
      .into(_db.settings)
      .insertOnConflictUpdate(SettingsCompanion.insert(key: _grantsKey, value: value, dirty: const Value(false)));

  /// 건강앱 연결을 끊으면 저장해 둔 하루 요약도 지워요.
  Future<void> clear() async {
    await _db.delete(_db.healthDays).go();
    await (_db.delete(_db.settings)..where((t) => t.key.equals(_grantsKey))).go();
  }
}
