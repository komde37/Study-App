import 'dart:math';

import 'package:drift/drift.dart';

import '../../design/tokens.dart';
import '../../domain/models.dart';
import '../../domain/study_stats.dart';
import '../db/database.dart';

/// 공부 쪽 데이터 한 묶음: 시험, 과목, 이번 주 할 일, 최근 4주 공부 기록.
class StudyState {
  const StudyState({
    this.exam,
    this.accent = AccentColor.blue,
    this.subjects = const [],
    this.tasks = const [],
    this.sessions = const [],
    this.goalAdjust = const {},
    this.suggestGoals = true,
    this.healthConsent = false,
  });

  final ExamInfo? exam;
  final AccentColor accent;

  /// 숨기지 않은 과목, 정한 순서대로.
  final List<Subject> subjects;

  /// 이번 주와 다음 주(월~다음 주 일) 할 일.
  final List<StudyTask> tasks;

  /// 최근 28일과 이번 주의 공부 기록.
  final List<StudySession> sessions;

  /// 이번 주에 컨디션 제안에 답한 날과 그날 하루 목표에 더한 분(거절하면 0).
  final Map<DateTime, int> goalAdjust;

  /// 컨디션에 맞춰 하루 목표를 바꾸자고 제안할지.
  final bool suggestGoals;

  /// 건강 기록 읽기에 동의했는지(민감정보 별도 동의). 연결을 끊으면 다시 물어봐요.
  final bool healthConsent;

  /// [day]의 하루 목표(컨디션 제안 반영).
  int goalOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    final g = dailyGoalMinutes + (goalAdjust[d] ?? 0);
    return g < 0 ? 0 : g;
  }

  /// [day]에 컨디션 제안에 이미 답했는지.
  bool answeredNudgeOn(DateTime day) => goalAdjust.containsKey(DateTime(day.year, day.month, day.day));

  StudySession? get running => sessions.where((s) => s.running).firstOrNull;

  /// 처음 연 상태(시험도 과목도 없음).
  bool get isEmpty => exam == null && subjects.isEmpty;

  /// 과목 목표를 다 더한 하루 목표.
  int get dailyGoalMinutes => subjects.fold(0, (sum, s) => sum + s.dailyGoalMinutes);
}

/// 앱이 읽는 할 일 범위: 이번 주 월요일부터 이만큼(이번 주와 다음 주).
const plannedDays = 14;

/// 과목, 할 일, 타이머 기록, 시험 날짜를 휴대폰 안 데이터베이스에 저장해요.
class StudyRepository {
  StudyRepository(this._db, {Random? random}) : _random = random ?? Random();

  final AppDatabase _db;
  final Random _random;

  static const _examName = 'exam.name';
  static const _examDate = 'exam.date';
  static const _accent = 'accent';
  static const _adjustPrefix = 'goal.adjust.';
  static const _suggestGoals = 'goal.suggest';
  static const _healthConsent = 'health.consent';

  /// 너무 짧은 기록(실수로 눌렀다 끈 것)은 버려요.
  static const minSessionSeconds = 60;

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 30).toRadixString(36)}';

  Future<StudyState> load(DateTime now) async {
    final settings = {for (final r in await _db.select(_db.settings).get()) r.key: r.value};
    final subjects =
        await (_db.select(_db.subjects)
              ..where((t) => t.archived.equals(false))
              ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
            .get();

    final weekStart = weekStartOf(now);
    // 할 일은 이번 주와 다음 주를 읽어요. 캘린더 탭에서 다음 주까지 계획할 수 있어요.
    final weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + plannedDays - 1);
    final tasks =
        await (_db.select(_db.tasks)
              ..where((t) => t.day.isBetweenValues(dayKey(weekStart), dayKey(weekEnd)))
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
            .get();

    final today = DateTime(now.year, now.month, now.day);
    final from = DateTime(today.year, today.month, today.day - 27);
    final sessionsFrom = from.isBefore(weekStart) ? from : weekStart;
    final sessions = await (_db.select(
      _db.studySessions,
    )..where((t) => t.end.isNull() | t.end.isBiggerOrEqualValue(sessionsFrom))).get();

    final examDate = settings[_examDate];
    return StudyState(
      exam: examDate == null ? null : ExamInfo(name: settings[_examName] ?? '', date: parseDayKey(examDate)),
      accent: AccentColor.values.where((a) => a.name == settings[_accent]).firstOrNull ?? AccentColor.blue,
      subjects: [
        for (final r in subjects)
          Subject(id: r.id, name: r.name, paletteIndex: r.paletteIndex, dailyGoalMinutes: r.dailyGoalMinutes),
      ],
      // 숨긴 과목의 할 일은 보여 주지 않아요.
      tasks: [
        for (final r in tasks)
          if (subjects.any((x) => x.id == r.subjectId)) _task(r),
      ],
      sessions: [
        for (final r in sessions)
          StudySession(id: r.id, subjectId: r.subjectId, taskId: r.taskId, start: r.start, end: r.end),
      ],
      goalAdjust: {
        for (var i = 0; i < 7; i++)
          if (settings['$_adjustPrefix${dayKey(DateTime(weekStart.year, weekStart.month, weekStart.day + i))}']
              case final v?)
            DateTime(weekStart.year, weekStart.month, weekStart.day + i): int.tryParse(v) ?? 0,
      },
      suggestGoals: settings[_suggestGoals] != 'off',
      healthConsent: settings[_healthConsent] != null,
    );
  }

  static StudyTask _task(TaskRow r) {
    final eventId = r.linkedEventId, eventStart = r.linkedEventStart;
    return StudyTask(
      id: r.id,
      subjectId: r.subjectId,
      title: r.title,
      day: parseDayKey(r.day),
      start: r.start,
      done: r.done,
      link: eventId == null || eventStart == null
          ? null
          : EventLink(eventId: eventId, eventStart: eventStart, eventTitle: r.linkedEventTitle ?? ''),
    );
  }

  /// [from]~[to]일(둘 다 포함)의 할 일. 숨긴 과목의 할 일은 빼요. 이번 주 밖도 읽어요.
  Future<List<StudyTask>> tasksBetween(DateTime from, DateTime to) async {
    final visible = _db.selectOnly(_db.subjects)
      ..addColumns([_db.subjects.id])
      ..where(_db.subjects.archived.equals(false));
    final rows =
        await (_db.select(_db.tasks)
              ..where((t) => t.day.isBetweenValues(dayKey(from), dayKey(to)) & t.subjectId.isInQuery(visible))
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
            .get();
    return [for (final r in rows) _task(r)];
  }

  // 설정

  Future<String?> setting(String key) async =>
      (await (_db.select(_db.settings)..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setSetting(String key, String value) =>
      _db.into(_db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));

  Future<void> setExam(String name, DateTime date) => _db.batch((b) {
    b.insertAllOnConflictUpdate(_db.settings, [
      SettingsCompanion.insert(key: _examName, value: name.trim()),
      SettingsCompanion.insert(key: _examDate, value: dayKey(date)),
    ]);
  });

  /// 컨디션 제안에 답한 것: 그날 하루 목표에 [minutes]분을 더해요(거절은 0).
  Future<void> setGoalAdjust(DateTime day, int minutes) => setSetting('$_adjustPrefix${dayKey(day)}', '$minutes');

  Future<void> setSuggestGoals(bool on) => setSetting(_suggestGoals, on ? 'on' : 'off');

  /// 건강 기록 읽기 동의. 동의한 날을 남기고, 철회하면 지워요.
  Future<void> setHealthConsent(DateTime? on) => on == null
      ? (_db.delete(_db.settings)..where((t) => t.key.equals(_healthConsent))).go()
      : setSetting(_healthConsent, dayKey(on));

  Future<void> setAccent(AccentColor accent) =>
      _db.into(_db.settings).insertOnConflictUpdate(SettingsCompanion.insert(key: _accent, value: accent.name));

  // 과목

  Future<Subject> addSubject({required String name, int? paletteIndex, int dailyGoalMinutes = 60}) async {
    final count = await _db.subjects.count().getSingle();
    final s = Subject(
      id: _newId(),
      name: name.trim(),
      paletteIndex: paletteIndex ?? count % SubjectPalettes.all.length,
      dailyGoalMinutes: dailyGoalMinutes,
    );
    await _db
        .into(_db.subjects)
        .insert(
          SubjectsCompanion.insert(
            id: s.id,
            name: s.name,
            paletteIndex: s.paletteIndex,
            dailyGoalMinutes: s.dailyGoalMinutes,
            sortOrder: count,
          ),
        );
    return s;
  }

  Future<void> updateSubject(Subject s) => (_db.update(_db.subjects)..where((t) => t.id.equals(s.id))).write(
    SubjectsCompanion(
      name: Value(s.name.trim()),
      paletteIndex: Value(s.paletteIndex),
      dailyGoalMinutes: Value(s.dailyGoalMinutes),
    ),
  );

  /// 공부 기록이 남아 있어서 지우지 않고 숨겨요. 그 과목의 안 한 할 일은 지워요.
  Future<void> archiveSubject(String id) => _db.transaction(() async {
    await (_db.update(
      _db.subjects,
    )..where((t) => t.id.equals(id))).write(const SubjectsCompanion(archived: Value(true)));
    await (_db.delete(_db.tasks)..where((t) => t.subjectId.equals(id) & t.done.equals(false))).go();
  });

  // 할 일

  Future<String> addTask({
    required String subjectId,
    required String title,
    required DateTime day,
    DateTime? start,
    EventLink? link,
  }) async {
    final id = _newId();
    await _db
        .into(_db.tasks)
        .insert(
          TasksCompanion.insert(
            id: id,
            subjectId: subjectId,
            title: title.trim(),
            day: dayKey(day),
            start: Value(start),
            linkedEventId: Value(link?.eventId),
            linkedEventStart: Value(link?.eventStart),
            linkedEventTitle: Value(link?.eventTitle),
            createdAt: DateTime.now(),
          ),
        );
    return id;
  }

  Future<void> updateTask(StudyTask t) => (_db.update(_db.tasks)..where((r) => r.id.equals(t.id))).write(
    TasksCompanion(
      subjectId: Value(t.subjectId),
      title: Value(t.title.trim()),
      day: t.onDay == null ? const Value.absent() : Value(dayKey(t.onDay!)),
      start: Value(t.start),
      done: Value(t.done),
      linkedEventId: Value(t.link?.eventId),
      linkedEventStart: Value(t.link?.eventStart),
      linkedEventTitle: Value(t.link?.eventTitle),
    ),
  );

  Future<void> setTaskDone(String id, bool done) =>
      (_db.update(_db.tasks)..where((t) => t.id.equals(id))).write(TasksCompanion(done: Value(done)));

  Future<void> deleteTask(String id) => (_db.delete(_db.tasks)..where((t) => t.id.equals(id))).go();

  // 타이머

  /// 재고 있던 것이 있으면 멈추고 새로 시작해요.
  Future<void> startTimer({required String subjectId, String? taskId, required DateTime now}) =>
      _db.transaction(() async {
        await stopTimer(now);
        await _db
            .into(_db.studySessions)
            .insert(StudySessionsCompanion.insert(subjectId: subjectId, taskId: Value(taskId), start: now));
      });

  /// 잘못 잰 기록을 지워요.
  Future<void> deleteSession(int id) => (_db.delete(_db.studySessions)..where((t) => t.id.equals(id))).go();

  Future<void> stopTimer(DateTime now) => _db.transaction(() async {
    final running = await (_db.select(_db.studySessions)..where((t) => t.end.isNull())).get();
    for (final r in running) {
      if (now.difference(r.start).inSeconds < minSessionSeconds) {
        await (_db.delete(_db.studySessions)..where((t) => t.id.equals(r.id))).go();
      } else {
        await (_db.update(
          _db.studySessions,
        )..where((t) => t.id.equals(r.id))).write(StudySessionsCompanion(end: Value(now)));
      }
    }
  });
}
