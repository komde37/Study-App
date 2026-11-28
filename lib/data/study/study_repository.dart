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
  });

  final ExamInfo? exam;
  final AccentColor accent;

  /// 숨기지 않은 과목, 정한 순서대로.
  final List<Subject> subjects;

  /// 이번 주(월~일) 할 일.
  final List<StudyTask> tasks;

  /// 최근 28일과 이번 주의 공부 기록.
  final List<StudySession> sessions;

  StudySession? get running => sessions.where((s) => s.running).firstOrNull;

  /// 처음 연 상태(시험도 과목도 없음).
  bool get isEmpty => exam == null && subjects.isEmpty;

  /// 과목 목표를 다 더한 하루 목표.
  int get dailyGoalMinutes => subjects.fold(0, (sum, s) => sum + s.dailyGoalMinutes);
}

/// 과목, 할 일, 타이머 기록, 시험 날짜를 휴대폰 안 데이터베이스에 저장해요.
class StudyRepository {
  StudyRepository(this._db, {Random? random}) : _random = random ?? Random();

  final AppDatabase _db;
  final Random _random;

  static const _examName = 'exam.name';
  static const _examDate = 'exam.date';
  static const _accent = 'accent';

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
    final weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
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
          if (subjects.any((x) => x.id == r.subjectId))
            StudyTask(
              id: r.id,
              subjectId: r.subjectId,
              title: r.title,
              day: parseDayKey(r.day),
              start: r.start,
              done: r.done,
              linkedEventId: r.linkedEventId,
            ),
      ],
      sessions: [
        for (final r in sessions)
          StudySession(id: r.id, subjectId: r.subjectId, taskId: r.taskId, start: r.start, end: r.end),
      ],
    );
  }

  // 설정

  Future<void> setExam(String name, DateTime date) => _db.batch((b) {
    b.insertAllOnConflictUpdate(_db.settings, [
      SettingsCompanion.insert(key: _examName, value: name.trim()),
      SettingsCompanion.insert(key: _examDate, value: dayKey(date)),
    ]);
  });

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
    String? linkedEventId,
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
            linkedEventId: Value(linkedEventId),
            createdAt: DateTime.now(),
          ),
        );
    return id;
  }

  Future<void> updateTask(StudyTask t) => (_db.update(_db.tasks)..where((r) => r.id.equals(t.id))).write(
    TasksCompanion(
      subjectId: Value(t.subjectId),
      title: Value(t.title.trim()),
      start: Value(t.start),
      done: Value(t.done),
      linkedEventId: Value(t.linkedEventId),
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
