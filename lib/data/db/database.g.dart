// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $HealthDaysTable extends HealthDays with TableInfo<$HealthDaysTable, HealthDay> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HealthDaysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sleepMinutesMeta = const VerificationMeta('sleepMinutes');
  @override
  late final GeneratedColumn<double> sleepMinutes = GeneratedColumn<double>(
    'sleep_minutes',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _hrvMeta = const VerificationMeta('hrv');
  @override
  late final GeneratedColumn<double> hrv = GeneratedColumn<double>(
    'hrv',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<List<double>?, String> stepsByHour = GeneratedColumn<String>(
    'steps_by_hour',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  ).withConverter<List<double>?>($HealthDaysTable.$converterstepsByHourn);
  @override
  late final GeneratedColumnWithTypeConverter<List<double>?, String> workoutByHour = GeneratedColumn<String>(
    'workout_by_hour',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  ).withConverter<List<double>?>($HealthDaysTable.$converterworkoutByHourn);
  static const VerificationMeta _fetchedAtMeta = const VerificationMeta('fetchedAt');
  @override
  late final GeneratedColumn<DateTime> fetchedAt = GeneratedColumn<DateTime>(
    'fetched_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [day, sleepMinutes, hrv, stepsByHour, workoutByHour, fetchedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'health_days';
  @override
  VerificationContext validateIntegrity(Insertable<HealthDay> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('day')) {
      context.handle(_dayMeta, day.isAcceptableOrUnknown(data['day']!, _dayMeta));
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('sleep_minutes')) {
      context.handle(_sleepMinutesMeta, sleepMinutes.isAcceptableOrUnknown(data['sleep_minutes']!, _sleepMinutesMeta));
    }
    if (data.containsKey('hrv')) {
      context.handle(_hrvMeta, hrv.isAcceptableOrUnknown(data['hrv']!, _hrvMeta));
    }
    if (data.containsKey('fetched_at')) {
      context.handle(_fetchedAtMeta, fetchedAt.isAcceptableOrUnknown(data['fetched_at']!, _fetchedAtMeta));
    } else if (isInserting) {
      context.missing(_fetchedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {day};
  @override
  HealthDay map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HealthDay(
      day: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}day'])!,
      sleepMinutes: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}sleep_minutes']),
      hrv: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}hrv']),
      stepsByHour: $HealthDaysTable.$converterstepsByHourn.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}steps_by_hour']),
      ),
      workoutByHour: $HealthDaysTable.$converterworkoutByHourn.fromSql(
        attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}workout_by_hour']),
      ),
      fetchedAt: attachedDatabase.typeMapping.read(DriftSqlType.dateTime, data['${effectivePrefix}fetched_at'])!,
    );
  }

  @override
  $HealthDaysTable createAlias(String alias) {
    return $HealthDaysTable(attachedDatabase, alias);
  }

  static TypeConverter<List<double>, String> $converterstepsByHour = const HourListConverter();
  static TypeConverter<List<double>?, String?> $converterstepsByHourn = NullAwareTypeConverter.wrap(
    $converterstepsByHour,
  );
  static TypeConverter<List<double>, String> $converterworkoutByHour = const HourListConverter();
  static TypeConverter<List<double>?, String?> $converterworkoutByHourn = NullAwareTypeConverter.wrap(
    $converterworkoutByHour,
  );
}

class HealthDay extends DataClass implements Insertable<HealthDay> {
  /// 날짜 'yyyy-mm-dd'.
  final String day;
  final double? sleepMinutes;
  final double? hrv;
  final List<double>? stepsByHour;
  final List<double>? workoutByHour;

  /// 마지막으로 건강앱에서 읽은 시각. 이틀 뒤 0시 이후에 읽었으면 다 정해진 날이에요.
  final DateTime fetchedAt;
  const HealthDay({
    required this.day,
    this.sleepMinutes,
    this.hrv,
    this.stepsByHour,
    this.workoutByHour,
    required this.fetchedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['day'] = Variable<String>(day);
    if (!nullToAbsent || sleepMinutes != null) {
      map['sleep_minutes'] = Variable<double>(sleepMinutes);
    }
    if (!nullToAbsent || hrv != null) {
      map['hrv'] = Variable<double>(hrv);
    }
    if (!nullToAbsent || stepsByHour != null) {
      map['steps_by_hour'] = Variable<String>($HealthDaysTable.$converterstepsByHourn.toSql(stepsByHour));
    }
    if (!nullToAbsent || workoutByHour != null) {
      map['workout_by_hour'] = Variable<String>($HealthDaysTable.$converterworkoutByHourn.toSql(workoutByHour));
    }
    map['fetched_at'] = Variable<DateTime>(fetchedAt);
    return map;
  }

  HealthDaysCompanion toCompanion(bool nullToAbsent) {
    return HealthDaysCompanion(
      day: Value(day),
      sleepMinutes: sleepMinutes == null && nullToAbsent ? const Value.absent() : Value(sleepMinutes),
      hrv: hrv == null && nullToAbsent ? const Value.absent() : Value(hrv),
      stepsByHour: stepsByHour == null && nullToAbsent ? const Value.absent() : Value(stepsByHour),
      workoutByHour: workoutByHour == null && nullToAbsent ? const Value.absent() : Value(workoutByHour),
      fetchedAt: Value(fetchedAt),
    );
  }

  factory HealthDay.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HealthDay(
      day: serializer.fromJson<String>(json['day']),
      sleepMinutes: serializer.fromJson<double?>(json['sleepMinutes']),
      hrv: serializer.fromJson<double?>(json['hrv']),
      stepsByHour: serializer.fromJson<List<double>?>(json['stepsByHour']),
      workoutByHour: serializer.fromJson<List<double>?>(json['workoutByHour']),
      fetchedAt: serializer.fromJson<DateTime>(json['fetchedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'day': serializer.toJson<String>(day),
      'sleepMinutes': serializer.toJson<double?>(sleepMinutes),
      'hrv': serializer.toJson<double?>(hrv),
      'stepsByHour': serializer.toJson<List<double>?>(stepsByHour),
      'workoutByHour': serializer.toJson<List<double>?>(workoutByHour),
      'fetchedAt': serializer.toJson<DateTime>(fetchedAt),
    };
  }

  HealthDay copyWith({
    String? day,
    Value<double?> sleepMinutes = const Value.absent(),
    Value<double?> hrv = const Value.absent(),
    Value<List<double>?> stepsByHour = const Value.absent(),
    Value<List<double>?> workoutByHour = const Value.absent(),
    DateTime? fetchedAt,
  }) => HealthDay(
    day: day ?? this.day,
    sleepMinutes: sleepMinutes.present ? sleepMinutes.value : this.sleepMinutes,
    hrv: hrv.present ? hrv.value : this.hrv,
    stepsByHour: stepsByHour.present ? stepsByHour.value : this.stepsByHour,
    workoutByHour: workoutByHour.present ? workoutByHour.value : this.workoutByHour,
    fetchedAt: fetchedAt ?? this.fetchedAt,
  );
  HealthDay copyWithCompanion(HealthDaysCompanion data) {
    return HealthDay(
      day: data.day.present ? data.day.value : this.day,
      sleepMinutes: data.sleepMinutes.present ? data.sleepMinutes.value : this.sleepMinutes,
      hrv: data.hrv.present ? data.hrv.value : this.hrv,
      stepsByHour: data.stepsByHour.present ? data.stepsByHour.value : this.stepsByHour,
      workoutByHour: data.workoutByHour.present ? data.workoutByHour.value : this.workoutByHour,
      fetchedAt: data.fetchedAt.present ? data.fetchedAt.value : this.fetchedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HealthDay(')
          ..write('day: $day, ')
          ..write('sleepMinutes: $sleepMinutes, ')
          ..write('hrv: $hrv, ')
          ..write('stepsByHour: $stepsByHour, ')
          ..write('workoutByHour: $workoutByHour, ')
          ..write('fetchedAt: $fetchedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(day, sleepMinutes, hrv, stepsByHour, workoutByHour, fetchedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HealthDay &&
          other.day == this.day &&
          other.sleepMinutes == this.sleepMinutes &&
          other.hrv == this.hrv &&
          other.stepsByHour == this.stepsByHour &&
          other.workoutByHour == this.workoutByHour &&
          other.fetchedAt == this.fetchedAt);
}

class HealthDaysCompanion extends UpdateCompanion<HealthDay> {
  final Value<String> day;
  final Value<double?> sleepMinutes;
  final Value<double?> hrv;
  final Value<List<double>?> stepsByHour;
  final Value<List<double>?> workoutByHour;
  final Value<DateTime> fetchedAt;
  final Value<int> rowid;
  const HealthDaysCompanion({
    this.day = const Value.absent(),
    this.sleepMinutes = const Value.absent(),
    this.hrv = const Value.absent(),
    this.stepsByHour = const Value.absent(),
    this.workoutByHour = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HealthDaysCompanion.insert({
    required String day,
    this.sleepMinutes = const Value.absent(),
    this.hrv = const Value.absent(),
    this.stepsByHour = const Value.absent(),
    this.workoutByHour = const Value.absent(),
    required DateTime fetchedAt,
    this.rowid = const Value.absent(),
  }) : day = Value(day),
       fetchedAt = Value(fetchedAt);
  static Insertable<HealthDay> custom({
    Expression<String>? day,
    Expression<double>? sleepMinutes,
    Expression<double>? hrv,
    Expression<String>? stepsByHour,
    Expression<String>? workoutByHour,
    Expression<DateTime>? fetchedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (day != null) 'day': day,
      if (sleepMinutes != null) 'sleep_minutes': sleepMinutes,
      if (hrv != null) 'hrv': hrv,
      if (stepsByHour != null) 'steps_by_hour': stepsByHour,
      if (workoutByHour != null) 'workout_by_hour': workoutByHour,
      if (fetchedAt != null) 'fetched_at': fetchedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HealthDaysCompanion copyWith({
    Value<String>? day,
    Value<double?>? sleepMinutes,
    Value<double?>? hrv,
    Value<List<double>?>? stepsByHour,
    Value<List<double>?>? workoutByHour,
    Value<DateTime>? fetchedAt,
    Value<int>? rowid,
  }) {
    return HealthDaysCompanion(
      day: day ?? this.day,
      sleepMinutes: sleepMinutes ?? this.sleepMinutes,
      hrv: hrv ?? this.hrv,
      stepsByHour: stepsByHour ?? this.stepsByHour,
      workoutByHour: workoutByHour ?? this.workoutByHour,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (sleepMinutes.present) {
      map['sleep_minutes'] = Variable<double>(sleepMinutes.value);
    }
    if (hrv.present) {
      map['hrv'] = Variable<double>(hrv.value);
    }
    if (stepsByHour.present) {
      map['steps_by_hour'] = Variable<String>($HealthDaysTable.$converterstepsByHourn.toSql(stepsByHour.value));
    }
    if (workoutByHour.present) {
      map['workout_by_hour'] = Variable<String>($HealthDaysTable.$converterworkoutByHourn.toSql(workoutByHour.value));
    }
    if (fetchedAt.present) {
      map['fetched_at'] = Variable<DateTime>(fetchedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HealthDaysCompanion(')
          ..write('day: $day, ')
          ..write('sleepMinutes: $sleepMinutes, ')
          ..write('hrv: $hrv, ')
          ..write('stepsByHour: $stepsByHour, ')
          ..write('workoutByHour: $workoutByHour, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $HealthDaysTable healthDays = $HealthDaysTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [healthDays];
}

typedef $$HealthDaysTableCreateCompanionBuilder = HealthDaysCompanion Function({
  required String day,
  Value<double?> sleepMinutes,
  Value<double?> hrv,
  Value<List<double>?> stepsByHour,
  Value<List<double>?> workoutByHour,
  required DateTime fetchedAt,
  Value<int> rowid,
});
typedef $$HealthDaysTableUpdateCompanionBuilder = HealthDaysCompanion Function({
  Value<String> day,
  Value<double?> sleepMinutes,
  Value<double?> hrv,
  Value<List<double>?> stepsByHour,
  Value<List<double>?> workoutByHour,
  Value<DateTime> fetchedAt,
  Value<int> rowid,
});

class $$HealthDaysTableFilterComposer extends Composer<_$AppDatabase, $HealthDaysTable> {
  $$HealthDaysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get day => $composableBuilder(column: $table.day, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get sleepMinutes =>
      $composableBuilder(column: $table.sleepMinutes, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get hrv => $composableBuilder(column: $table.hrv, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<List<double>?, List<double>, String> get stepsByHour =>
      $composableBuilder(column: $table.stepsByHour, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnWithTypeConverterFilters<List<double>?, List<double>, String> get workoutByHour =>
      $composableBuilder(column: $table.workoutByHour, builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<DateTime> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnFilters(column));
}

class $$HealthDaysTableOrderingComposer extends Composer<_$AppDatabase, $HealthDaysTable> {
  $$HealthDaysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get sleepMinutes =>
      $composableBuilder(column: $table.sleepMinutes, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get hrv =>
      $composableBuilder(column: $table.hrv, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get stepsByHour =>
      $composableBuilder(column: $table.stepsByHour, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get workoutByHour =>
      $composableBuilder(column: $table.workoutByHour, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnOrderings(column));
}

class $$HealthDaysTableAnnotationComposer extends Composer<_$AppDatabase, $HealthDaysTable> {
  $$HealthDaysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get day => $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<double> get sleepMinutes =>
      $composableBuilder(column: $table.sleepMinutes, builder: (column) => column);

  GeneratedColumn<double> get hrv => $composableBuilder(column: $table.hrv, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<double>?, String> get stepsByHour =>
      $composableBuilder(column: $table.stepsByHour, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<double>?, String> get workoutByHour =>
      $composableBuilder(column: $table.workoutByHour, builder: (column) => column);

  GeneratedColumn<DateTime> get fetchedAt => $composableBuilder(column: $table.fetchedAt, builder: (column) => column);
}

class $$HealthDaysTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HealthDaysTable,
          HealthDay,
          $$HealthDaysTableFilterComposer,
          $$HealthDaysTableOrderingComposer,
          $$HealthDaysTableAnnotationComposer,
          $$HealthDaysTableCreateCompanionBuilder,
          $$HealthDaysTableUpdateCompanionBuilder,
          (HealthDay, BaseReferences<_$AppDatabase, $HealthDaysTable, HealthDay>),
          HealthDay,
          PrefetchHooks Function()
        > {
  $$HealthDaysTableTableManager(_$AppDatabase db, $HealthDaysTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$HealthDaysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$HealthDaysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$HealthDaysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> day = const Value.absent(),
                Value<double?> sleepMinutes = const Value.absent(),
                Value<double?> hrv = const Value.absent(),
                Value<List<double>?> stepsByHour = const Value.absent(),
                Value<List<double>?> workoutByHour = const Value.absent(),
                Value<DateTime> fetchedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HealthDaysCompanion(
                day: day,
                sleepMinutes: sleepMinutes,
                hrv: hrv,
                stepsByHour: stepsByHour,
                workoutByHour: workoutByHour,
                fetchedAt: fetchedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String day,
                Value<double?> sleepMinutes = const Value.absent(),
                Value<double?> hrv = const Value.absent(),
                Value<List<double>?> stepsByHour = const Value.absent(),
                Value<List<double>?> workoutByHour = const Value.absent(),
                required DateTime fetchedAt,
                Value<int> rowid = const Value.absent(),
              }) => HealthDaysCompanion.insert(
                day: day,
                sleepMinutes: sleepMinutes,
                hrv: hrv,
                stepsByHour: stepsByHour,
                workoutByHour: workoutByHour,
                fetchedAt: fetchedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HealthDaysTable, HealthDay>(table),
                  BaseReferences<_$AppDatabase, $HealthDaysTable, HealthDay>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$HealthDaysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HealthDaysTable,
      HealthDay,
      $$HealthDaysTableFilterComposer,
      $$HealthDaysTableOrderingComposer,
      $$HealthDaysTableAnnotationComposer,
      $$HealthDaysTableCreateCompanionBuilder,
      $$HealthDaysTableUpdateCompanionBuilder,
      (HealthDay, BaseReferences<_$AppDatabase, $HealthDaysTable, HealthDay>),
      HealthDay,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$HealthDaysTableTableManager get healthDays => $$HealthDaysTableTableManager(_db, _db.healthDays);
}
