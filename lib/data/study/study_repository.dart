import 'dart:math';

import 'package:drift/drift.dart';

import '../../design/tokens.dart';
import '../../domain/models.dart';
import '../../domain/study_stats.dart';
import '../db/database.dart';
import '../db/text_limits.dart';
import '../sync/sync_keys.dart';

/// 앱 데이터 한 묶음: 다가오는 날, 분류, 이번 주 할 일, 보류함, 최근 4주 집중 기록.
class StudyState {
  const StudyState({
    this.exam,
    this.accent = AccentColor.blue,
    this.subjects = const [],
    this.tasks = const [],
    this.held = const [],
    this.dropped = const [],
    this.weekTasks = const [],
    this.lastWeekUndone = 0,
    this.notes = const [],
    this.sessions = const [],
    this.goalAdjust = const {},
    this.suggestGoals = true,
    this.healthConsent = false,
  });

  final ExamInfo? exam;
  final AccentColor accent;

  /// 숨기지 않은 과목, 정한 순서대로.
  final List<Subject> subjects;

  /// 이번 주와 다음 주(월~다음 주 일) 진행 중인 할 일. 보류 · 제외한 할 일은 빠져요.
  final List<StudyTask> tasks;

  /// 보류함: 날짜를 정하지 않고 보류한 할 일(날 상관없이), 보류한 순서대로.
  final List<StudyTask> held;

  /// 이번 주와 다음 주에 제외한 할 일(그날 회고에 줄 그어 보여요).
  final List<StudyTask> dropped;

  /// 이번 주 · 다음 주 할 일(날을 정하지 않은 일, day는 그 주 월요일). 지난주까지 못 한 것은 그대로 넘어와요.
  final List<StudyTask> weekTasks;

  /// 지난주에 못 한(진행 중인, 날이 있는) 할 일 수. 주간 회고에서 다음 주로 · 보류 · 제외를 정해요.
  final int lastWeekUndone;

  /// 이번 주와 다음 주의 빠른 기록(일정 · 메모 · 생각 · 회고), 적은 순서대로. 지난주 주간 회고도 있어요.
  final List<Note> notes;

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

  /// 과목 목표를 다 더한 하루 목표.
  int get dailyGoalMinutes => subjects.fold(0, (sum, s) => sum + s.dailyGoalMinutes);
}

/// 앱이 읽는 할 일 범위: 이번 주 월요일부터 이만큼(이번 주와 다음 주).
const plannedDays = 14;

/// 과목, 할 일, 타이머 기록, 시험 날짜를 휴대폰 안 데이터베이스에 저장해요.
///
/// 고칠 때마다 줄에 고친 시각(updatedAt)과 "서버에 올릴 것" 표시(dirty)를 남기고, 지운 할 일과 타이머 기록은
/// 지움 표시 표(tombstones)에 남겨요. 로그인하지 않았으면 동기화가 이 표시를 쓰지 않아요.
class StudyRepository {
  StudyRepository(this._db, {Random? random, DateTime Function()? clock})
    : _random = random ?? Random(),
      _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final Random _random;
  final DateTime Function() _clock;
  int _lastStamp = 0;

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

  /// 고친 시각(밀리초). 다른 폰에서 받은 가장 늦은 시각보다 늘 커서, 받은 뒤에 이 폰에서 고친 것이 이겨요.
  /// 폰 시계가 다른 폰보다 늦어도 마찬가지예요.
  Future<int> _stamp() async {
    final floor = int.tryParse(await setting(SyncKeys.clock) ?? '') ?? 0;
    var t = _clock().millisecondsSinceEpoch;
    if (t <= floor) t = floor + 1;
    if (t <= _lastStamp) t = _lastStamp + 1;
    return _lastStamp = t;
  }

  Future<void> _tombstone(String kind, String id, int stamp) =>
      _db.into(_db.tombstones).insertOnConflictUpdate(TombstonesCompanion.insert(kind: kind, id: id, updatedAt: stamp));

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
    // 시간표에 오르는 할 일(진행 중)과 그날 제외한 할 일. 보류 · 이번 주 할 일은 아래에서 따로 읽어요.
    final tasks =
        await (_db.select(_db.tasks)
              ..where(
                (t) =>
                    t.day.isBetweenValues(dayKey(weekStart), dayKey(weekEnd)) &
                    (t.state.isNull() | t.state.equals('drop')),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
            .get();
    final held =
        await (_db.select(_db.tasks)
              ..where((t) => t.state.equals('hold'))
              ..orderBy([(t) => OrderingTerm(expression: t.updatedAt)]))
            .get();
    final weekly =
        await (_db.select(_db.tasks)
              ..where(
                (t) =>
                    t.state.equals('week') &
                    (t.day.isBetweenValues(dayKey(weekStart), dayKey(weekEnd)) |
                        (t.done.equals(false) & t.day.isSmallerThanValue(dayKey(weekStart)))),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
            .get();

    final lastWeek = DateTime(weekStart.year, weekStart.month, weekStart.day - 7);
    final lastWeekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day - 1);
    final lastUndone =
        await (_db.select(_db.tasks)..where(
              (t) =>
                  t.day.isBetweenValues(dayKey(lastWeek), dayKey(lastWeekEnd)) &
                  t.state.isNull() &
                  t.done.equals(false),
            ))
            .get();

    final notes =
        await (_db.select(_db.notes)
              ..where(
                (t) =>
                    t.day.isBetweenValues(dayKey(weekStart), dayKey(weekEnd)) |
                    (t.kind.equals(NoteKind.weekReview.name) & t.day.equals(dayKey(lastWeek))) |
                    // 습관은 만든 날과 상관없이 늘 읽어요(한 날 기록은 이번 주 · 다음 주 것만).
                    t.kind.equals(NoteKind.habit.name),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
            .get();

    final today = DateTime(now.year, now.month, now.day);
    final from = DateTime(today.year, today.month, today.day - 27);
    final sessionsFrom = from.isBefore(weekStart) ? from : weekStart;
    final sessions = await (_db.select(
      _db.studySessions,
    )..where((t) => t.end.isNull() | t.end.isBiggerOrEqualValue(sessionsFrom))).get();

    bool visible(TaskRow r) => r.subjectId == null || subjects.any((x) => x.id == r.subjectId);
    final examDate = settings[_examDate];
    return StudyState(
      exam: examDate == null ? null : ExamInfo(name: settings[_examName] ?? '', date: parseDayKey(examDate)),
      accent: AccentColor.values.where((a) => a.name == settings[_accent]).firstOrNull ?? AccentColor.blue,
      subjects: [
        for (final r in subjects)
          Subject(id: r.id, name: r.name, paletteIndex: r.paletteIndex, dailyGoalMinutes: r.dailyGoalMinutes),
      ],
      // 숨긴 분류의 할 일은 보여 주지 않아요. 분류 없는 할 일은 늘 보여요.
      tasks: [
        for (final r in tasks)
          if (r.state == null && visible(r)) _task(r),
      ],
      held: [
        for (final r in held)
          if (visible(r)) _task(r),
      ],
      dropped: [
        for (final r in tasks)
          if (r.state == TaskState.dropped.stored && visible(r)) _task(r),
      ],
      weekTasks: [
        for (final r in weekly)
          if (visible(r)) _task(r),
      ],
      lastWeekUndone: lastUndone.where(visible).length,
      notes: [for (final r in notes) ?_note(r)],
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
      movedFrom: r.movedFrom == null ? null : parseDayKey(r.movedFrom!),
      state: TaskState.parse(r.state),
    );
  }

  /// 모르는 종류(새 판 앱이 쓴 것)는 건너뛰어요.
  static Note? _note(NoteRow r) {
    final kind = NoteKind.values.where((k) => k.name == r.kind).firstOrNull;
    if (kind == null) return null;
    return Note(id: r.id, day: parseDayKey(r.day), kind: kind, body: r.body, start: r.start, end: r.end);
  }

  /// 주간 회고에 쓰는 [weekStart](월요일) 주의 할 일: 그 주에 날이 있는 할 일(진행 중 · 제외 · 이번 주 할 일)과
  /// 그 전 주에서 넘어온 못 한 이번 주 할 일. 보류한 것은 빼요. 숨긴 분류의 할 일도 빼요.
  Future<List<StudyTask>> tasksOfWeek(DateTime weekStart) async {
    final end = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
    final subjects = await (_db.select(_db.subjects)..where((t) => t.archived.equals(false))).get();
    final rows =
        await (_db.select(_db.tasks)
              ..where(
                (t) =>
                    (t.day.isBetweenValues(dayKey(weekStart), dayKey(end)) &
                        (t.state.isNull() | t.state.isIn(['drop', 'week']))) |
                    (t.state.equals('week') & t.done.equals(false) & t.day.isSmallerThanValue(dayKey(weekStart))),
              )
              ..orderBy([
                (t) => OrderingTerm(expression: t.day),
                (t) => OrderingTerm(expression: t.start, nulls: NullsOrder.last),
                (t) => OrderingTerm(expression: t.createdAt),
              ]))
            .get();
    return [
      for (final r in rows)
        if (r.subjectId == null || subjects.any((x) => x.id == r.subjectId)) _task(r),
    ];
  }

  /// [from]~[to]일(둘 다 포함)의 빠른 기록(앱 일정 · 메모 · 생각 · 회고). 이번 주 밖도 읽어요.
  Future<List<Note>> notesBetween(DateTime from, DateTime to) async {
    final rows =
        await (_db.select(_db.notes)
              ..where((t) => t.day.isBetweenValues(dayKey(from), dayKey(to)))
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
            .get();
    return [for (final r in rows) ?_note(r)];
  }

  /// [from]~[to]일(둘 다 포함)의 진행 중인 할 일. 숨긴 분류의 할 일, 보류 · 제외한 할 일은 빼요
  /// (분류 없는 할 일은 넣어요). 이번 주 밖도 읽어요. 알림 · 일정 변경 확인에 써요.
  Future<List<StudyTask>> tasksBetween(DateTime from, DateTime to) async {
    final visible = _db.selectOnly(_db.subjects)
      ..addColumns([_db.subjects.id])
      ..where(_db.subjects.archived.equals(false));
    final rows =
        await (_db.select(_db.tasks)
              ..where(
                (t) =>
                    t.day.isBetweenValues(dayKey(from), dayKey(to)) &
                    t.state.isNull() &
                    (t.subjectId.isNull() | t.subjectId.isInQuery(visible)),
              )
              ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
            .get();
    return [for (final r in rows) _task(r)];
  }

  // 설정

  Future<String?> setting(String key) async =>
      (await (_db.select(_db.settings)..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setSetting(String key, String value) async {
    final stamp = await _stamp();
    await _db
        .into(_db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(key: key, value: value, updatedAt: Value(stamp), dirty: const Value(true)),
        );
  }

  Future<void> setExam(String name, DateTime date) async {
    final stamp = await _stamp();
    await _db.batch((b) {
      b.insertAllOnConflictUpdate(_db.settings, [
        SettingsCompanion.insert(
          key: _examName,
          value: TextLimits.clip(name.trim(), TextLimits.settingValue),
          updatedAt: Value(stamp),
          dirty: const Value(true),
        ),
        SettingsCompanion.insert(
          key: _examDate,
          value: dayKey(date),
          updatedAt: Value(stamp),
          dirty: const Value(true),
        ),
      ]);
    });
  }

  /// 다가오는 날을 지워요. 다른 폰에도 지운 것이 가도록 지움 표시를 남겨요.
  Future<void> clearExam() async {
    final stamp = await _stamp();
    await _db.transaction(() async {
      for (final key in [_examName, _examDate]) {
        final n = await (_db.delete(_db.settings)..where((t) => t.key.equals(key))).go();
        if (n > 0) await _tombstone('settings', key, stamp);
      }
    });
  }

  /// 컨디션 제안에 답한 것: 그날 하루 목표에 [minutes]분을 더해요(거절은 0).
  Future<void> setGoalAdjust(DateTime day, int minutes) => setSetting('$_adjustPrefix${dayKey(day)}', '$minutes');

  Future<void> setSuggestGoals(bool on) => setSetting(_suggestGoals, on ? 'on' : 'off');

  /// 건강 기록 읽기 동의. 동의한 날을 남기고, 철회하면 지워요.
  Future<void> setHealthConsent(DateTime? on) => on == null
      ? (_db.delete(_db.settings)..where((t) => t.key.equals(_healthConsent))).go()
      : setSetting(_healthConsent, dayKey(on));

  Future<void> setAccent(AccentColor accent) => setSetting(_accent, accent.name);

  // 과목

  Future<Subject> addSubject({required String name, int? paletteIndex, int dailyGoalMinutes = 60}) async {
    final count = await _db.subjects.count().getSingle();
    final stamp = await _stamp();
    final s = Subject(
      id: _newId(),
      name: TextLimits.clip(name.trim(), TextLimits.subjectName),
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
            updatedAt: Value(stamp),
          ),
        );
    return s;
  }

  Future<void> updateSubject(Subject s) async {
    final stamp = await _stamp();
    await (_db.update(_db.subjects)..where((t) => t.id.equals(s.id))).write(
      SubjectsCompanion(
        name: Value(TextLimits.clip(s.name.trim(), TextLimits.subjectName)),
        paletteIndex: Value(s.paletteIndex),
        dailyGoalMinutes: Value(s.dailyGoalMinutes),
        updatedAt: Value(stamp),
        dirty: const Value(true),
      ),
    );
  }

  /// 공부 기록이 남아 있어서 지우지 않고 숨겨요. 그 과목의 안 한 할 일은 지워요.
  Future<void> archiveSubject(String id) => _db.transaction(() async {
    final stamp = await _stamp();
    await (_db.update(_db.subjects)..where((t) => t.id.equals(id))).write(
      SubjectsCompanion(archived: const Value(true), updatedAt: Value(stamp), dirty: const Value(true)),
    );
    // 분류를 지워도 할 일은 남아요: "분류 없음"으로 바꿔 다른 폰에도 보내요.
    await (_db.update(_db.tasks)..where((t) => t.subjectId.equals(id))).write(
      TasksCompanion(subjectId: const Value(null), updatedAt: Value(stamp), dirty: const Value(true)),
    );
  });

  // 할 일

  Future<String> addTask({
    String? subjectId,
    required String title,
    required DateTime day,
    DateTime? start,
    EventLink? link,
    TaskState state = TaskState.open,
  }) async {
    final id = _newId();
    final stamp = await _stamp();
    await _db
        .into(_db.tasks)
        .insert(
          TasksCompanion.insert(
            id: id,
            subjectId: Value(subjectId),
            title: TextLimits.clip(title.trim(), TextLimits.taskTitle),
            day: dayKey(day),
            start: Value(start),
            state: Value(state.stored),
            linkedEventId: Value(link?.eventId),
            linkedEventStart: Value(link?.eventStart),
            linkedEventTitle: Value(link?.eventTitle),
            createdAt: DateTime.now(),
            updatedAt: Value(stamp),
          ),
        );
    return id;
  }

  Future<void> updateTask(StudyTask t) async {
    final stamp = await _stamp();
    await (_db.update(_db.tasks)..where((r) => r.id.equals(t.id))).write(
      TasksCompanion(
        subjectId: Value(t.subjectId),
        title: Value(TextLimits.clip(t.title.trim(), TextLimits.taskTitle)),
        day: t.onDay == null ? const Value.absent() : Value(dayKey(t.onDay!)),
        start: Value(t.start),
        done: Value(t.done),
        linkedEventId: Value(t.link?.eventId),
        linkedEventStart: Value(t.link?.eventStart),
        linkedEventTitle: Value(t.link?.eventTitle),
        movedFrom: Value(t.movedFrom == null ? null : dayKey(t.movedFrom!)),
        state: Value(t.state.stored),
        updatedAt: Value(stamp),
        dirty: const Value(true),
      ),
    );
  }

  /// 여러 할 일을 한 번에 옮겨요(남은 일 다시 배치, 못 한 일 내일로). 하나라도 실패하면 아무것도 안 바뀌어요.
  Future<void> updateTasks(List<StudyTask> tasks) => _db.transaction(() async {
    for (final t in tasks) {
      await updateTask(t);
    }
  });

  Future<void> setTaskDone(String id, bool done) async {
    final stamp = await _stamp();
    await (_db.update(_db.tasks)..where((t) => t.id.equals(id))).write(
      TasksCompanion(done: Value(done), updatedAt: Value(stamp), dirty: const Value(true)),
    );
  }

  Future<void> deleteTask(String id) => _db.transaction(() async {
    final stamp = await _stamp();
    final deleted = await (_db.delete(_db.tasks)..where((t) => t.id.equals(id))).go();
    if (deleted > 0) await _tombstone('tasks', id, stamp);
  });

  // 빠른 기록

  Future<String> addNote({
    required NoteKind kind,
    required DateTime day,
    required String body,
    DateTime? start,
    DateTime? end,
  }) async {
    final id = _newId();
    final stamp = await _stamp();
    await _db
        .into(_db.notes)
        .insert(
          NotesCompanion.insert(
            id: id,
            day: dayKey(day),
            kind: kind.name,
            body: TextLimits.clip(body.trim(), TextLimits.noteBody),
            start: Value(start),
            end: Value(end),
            createdAt: DateTime.now(),
            updatedAt: Value(stamp),
          ),
        );
    return id;
  }

  Future<void> updateNote(Note n) async {
    final stamp = await _stamp();
    await (_db.update(_db.notes)..where((r) => r.id.equals(n.id))).write(
      NotesCompanion(
        day: Value(dayKey(n.day)),
        kind: Value(n.kind.name),
        body: Value(TextLimits.clip(n.body.trim(), TextLimits.noteBody)),
        start: Value(n.start),
        end: Value(n.end),
        updatedAt: Value(stamp),
        dirty: const Value(true),
      ),
    );
  }

  Future<void> deleteNote(String id) => _db.transaction(() async {
    final stamp = await _stamp();
    final deleted = await (_db.delete(_db.notes)..where((t) => t.id.equals(id))).go();
    if (deleted > 0) await _tombstone('notes', id, stamp);
  });

  /// 하루 회고 한 줄. 비우면 지워요.
  Future<void> setReview(DateTime day, String body) =>
      _setReviewNote(id: Note.reviewId(dayKey(day)), day: day, kind: NoteKind.review, body: body);

  /// 주간 회고 한 줄([weekStart]는 그 주 월요일). 비우면 지워요.
  Future<void> setWeekReview(DateTime weekStart, String body) =>
      _setReviewNote(id: Note.weekReviewId(dayKey(weekStart)), day: weekStart, kind: NoteKind.weekReview, body: body);

  Future<void> _setReviewNote({
    required String id,
    required DateTime day,
    required NoteKind kind,
    required String body,
  }) async {
    final text = TextLimits.clip(body.trim(), TextLimits.noteBody);
    if (text.isEmpty) return deleteNote(id);
    final stamp = await _stamp();
    await _db
        .into(_db.notes)
        .insertOnConflictUpdate(
          NotesCompanion.insert(
            id: id,
            day: dayKey(day),
            kind: kind.name,
            body: text,
            createdAt: DateTime.now(),
            updatedAt: Value(stamp),
            dirty: const Value(true),
          ),
        );
  }

  // 습관(해빗 트래커): 빠른 기록 표에 종류 habit · habitCheck로 적어요(DB 판을 올리지 않아요).

  /// 습관을 더해요. [today]는 만든 날로 남아요.
  Future<String> addHabit(String name, DateTime today) => addNote(kind: NoteKind.habit, day: today, body: name);

  /// 습관과 그 습관을 한 날 기록을 모두 지워요(다른 폰에서도).
  Future<void> deleteHabit(String id) => _db.transaction(() async {
    final checks = await (_db.select(
      _db.notes,
    )..where((t) => t.kind.equals(NoteKind.habitCheck.name) & t.body.equals(id))).get();
    for (final c in checks) {
      await deleteNote(c.id);
    }
    await deleteNote(id);
  });

  /// [habitId] 습관을 [day]에 했다고(또는 안 했다고) 적어요.
  Future<void> setHabitDone(String habitId, DateTime day, bool done) async {
    final id = Note.habitCheckId(habitId, dayKey(day));
    if (!done) return deleteNote(id);
    final stamp = await _stamp();
    await _db
        .into(_db.notes)
        .insertOnConflictUpdate(
          NotesCompanion.insert(
            id: id,
            day: dayKey(day),
            kind: NoteKind.habitCheck.name,
            body: habitId,
            createdAt: DateTime.now(),
            updatedAt: Value(stamp),
            dirty: const Value(true),
          ),
        );
  }

  // 타이머

  /// 재고 있던 것이 있으면 멈추고 새로 시작해요.
  /// 재고 있는 기록은 이 폰에만 있고, 멈춘 뒤에 서버로 올려요.
  /// 타이머를 시작해요. 분류 없는 할 일이면 [subjectId]는 null이에요.
  Future<void> startTimer({String? subjectId, String? taskId, required DateTime now}) => _db.transaction(() async {
    await stopTimer(now);
    final stamp = await _stamp();
    await _db
        .into(_db.studySessions)
        .insert(
          StudySessionsCompanion.insert(
            subjectId: Value(subjectId),
            taskId: Value(taskId),
            start: now,
            uid: Value(_newId()),
            updatedAt: Value(stamp),
          ),
        );
  });

  /// 잘못 잰 기록을 지워요.
  Future<void> deleteSession(int id) => _db.transaction(() async {
    final row = await (_db.select(_db.studySessions)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) return;
    final stamp = await _stamp();
    await (_db.delete(_db.studySessions)..where((t) => t.id.equals(id))).go();
    // 재고 있던 기록은 서버에 올라간 적이 없어요.
    if (row.end != null && row.uid.isNotEmpty) await _tombstone('study_sessions', row.uid, stamp);
  });

  Future<void> stopTimer(DateTime now) => _db.transaction(() async {
    final running = await (_db.select(_db.studySessions)..where((t) => t.end.isNull())).get();
    for (final r in running) {
      if (now.difference(r.start).inSeconds < minSessionSeconds) {
        await (_db.delete(_db.studySessions)..where((t) => t.id.equals(r.id))).go();
      } else {
        final stamp = await _stamp();
        await (_db.update(_db.studySessions)..where((t) => t.id.equals(r.id))).write(
          StudySessionsCompanion(end: Value(now), updatedAt: Value(stamp), dirty: const Value(true)),
        );
      }
    }
  });
}
