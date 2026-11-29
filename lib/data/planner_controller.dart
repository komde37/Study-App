import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/dates.dart';
import '../domain/focus_window.dart';
import '../domain/models.dart';
import '../domain/study_stats.dart';
import 'app_database.dart';
import 'sample_seed.dart';

/// 과목 표시용 이름과 색.
class SubjectStyle {
  const SubjectStyle({
    required this.id,
    required this.name,
    required this.color,
    required this.goalMinutes,
  });

  final String id;
  final String name;
  final Color color;
  final int goalMinutes;
}

/// 기기 DB를 읽고 쓰는 곳. 화면은 이 값만 보고 그려요.
class PlannerController extends ChangeNotifier {
  PlannerController(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final DateTime Function() _clock;

  DateTime get now => _clock();
  DateTime get today {
    final n = now;
    return DateTime(n.year, n.month, n.day);
  }

  bool loaded = false;
  List<SubjectStyle> subjects = const [];
  List<TaskRow> todayTaskRows = const [];

  /// 최근 28일 집중 기록.
  List<FocusSession> sessions = const [];
  DateTime examDate = DateTime(2027, 3, 20);
  int dailyGoalMinutes = 360;

  /// 첫 실행 때 넣은 예시 데이터가 남아 있는지.
  bool hasSampleData = false;

  Map<String, SubjectStyle> get subjectById => {
    for (final s in subjects) s.id: s,
  };

  List<StudyTask> get todayTasks => [
    for (final t in todayTaskRows)
      StudyTask(
        id: '${t.id}',
        subjectId: t.subjectId,
        title: t.title,
        startMinute: t.startMinute,
        durationMinutes: t.durationMinutes,
        done: t.done,
      ),
  ];

  Map<int, int> get focusByHour => minutesByHour(sessions);
  FocusWindow? get focusWindow => bestFocusWindow(focusByHour);
  int get studiedTodayMinutes => studyMinutesOn(sessions, today);
  List<double> get thisWeekProgress =>
      weekProgress(sessions, mondayOf(today), dailyGoalMinutes);
  Map<String, double> get subjectProgressToday => subjectProgress(
    sessions,
    today,
    {for (final s in subjects) s.id: s.goalMinutes},
  );
  int studiedTodayFor(String subjectId) =>
      studyMinutesOn(sessions.where((s) => s.subjectId == subjectId), today);

  Future<void> load() async {
    final count = await db.subjects.count().getSingle();
    if (count == 0) await seedFirstRun(db, now);
    await _reload();
  }

  Future<void> _reload() async {
    final subjectRows = await (db.select(
      db.subjects,
    )..orderBy([(s) => OrderingTerm(expression: s.sortOrder)])).get();
    subjects = [
      for (final r in subjectRows)
        SubjectStyle(
          id: r.id,
          name: r.name,
          color: Color(r.color),
          goalMinutes: r.dailyGoalMinutes,
        ),
    ];
    final day = today;
    todayTaskRows =
        await (db.select(db.tasks)
              ..where((t) => t.day.equals(day))
              ..orderBy([(t) => OrderingTerm(expression: t.startMinute)]))
            .get();
    final from = DateTime(day.year, day.month, day.day - 28);
    final sessionRows = await (db.select(
      db.focusSessions,
    )..where((s) => s.start.isBiggerOrEqualValue(from))).get();
    sessions = [
      for (final r in sessionRows)
        FocusSession(
          start: r.start,
          minutes: r.minutes,
          subjectId: r.subjectId,
        ),
    ];
    final settings = {
      for (final r in await db.select(db.settings).get()) r.key: r.value,
    };
    examDate = DateTime.tryParse(settings['examDate'] ?? '') ?? examDate;
    dailyGoalMinutes =
        int.tryParse(settings['dailyGoalMinutes'] ?? '') ?? dailyGoalMinutes;
    hasSampleData = settings['sampleData'] == 'on';
    loaded = true;
    notifyListeners();
  }

  Future<void> toggleTask(String id) async {
    final taskId = int.parse(id);
    final row = todayTaskRows.firstWhere((t) => t.id == taskId);
    await (db.update(db.tasks)..where((t) => t.id.equals(taskId))).write(
      TasksCompanion(done: Value(!row.done)),
    );
    await _reload();
  }

  Future<void> addTask({
    required String subjectId,
    required String title,
    required int startMinute,
    int durationMinutes = 60,
  }) async {
    await db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(
            subjectId: subjectId,
            title: title,
            day: today,
            startMinute: startMinute,
            durationMinutes: Value(durationMinutes),
          ),
        );
    await _reload();
  }

  /// 할 일을 [minutes]분 뒤로 미뤄요(자정을 넘기지 않게 23:30까지).
  Future<void> postponeTask(String id, {int minutes = 30}) async {
    final taskId = int.parse(id);
    final row = todayTaskRows.firstWhere((t) => t.id == taskId);
    final next = (row.startMinute + minutes).clamp(0, 23 * 60 + 30);
    await (db.update(db.tasks)..where((t) => t.id.equals(taskId))).write(
      TasksCompanion(startMinute: Value(next)),
    );
    await _reload();
  }

  Future<void> deleteTask(String id) async {
    await (db.delete(db.tasks)..where((t) => t.id.equals(int.parse(id)))).go();
    await _reload();
  }

  /// 타이머 기록 저장. 1분보다 짧으면 저장하지 않아요.
  Future<bool> addFocusSession({
    required String subjectId,
    String? taskId,
    required DateTime start,
    required int minutes,
  }) async {
    if (minutes < 1) return false;
    await db
        .into(db.focusSessions)
        .insert(
          FocusSessionsCompanion.insert(
            subjectId: subjectId,
            taskId: Value(taskId == null ? null : int.tryParse(taskId)),
            start: start,
            minutes: minutes,
          ),
        );
    await _reload();
    return true;
  }

  Future<void> _setSetting(String key, String value) => db
      .into(db.settings)
      .insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));

  Future<void> setExamDate(DateTime date) async {
    final d =
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    await _setSetting('examDate', d);
    await _reload();
  }

  Future<void> setDailyGoal(int minutes) async {
    await _setSetting('dailyGoalMinutes', '${minutes.clamp(30, 16 * 60)}');
    await _reload();
  }

  Future<void> setSubjectGoal(String subjectId, int minutes) async {
    await (db.update(db.subjects)..where((s) => s.id.equals(subjectId))).write(
      SubjectsCompanion(dailyGoalMinutes: Value(minutes.clamp(0, 12 * 60))),
    );
    await _reload();
  }

  /// 예시 할 일과 예시 집중 기록만 지워요. 과목과 내가 넣은 데이터는 남아요.
  Future<void> clearSampleData() async {
    await (db.delete(db.tasks)..where((t) => t.isSample.equals(true))).go();
    await (db.delete(
      db.focusSessions,
    )..where((s) => s.isSample.equals(true))).go();
    await _setSetting('sampleData', 'off');
    await _reload();
  }
}
