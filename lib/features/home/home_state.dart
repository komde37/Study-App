import '../../data/health/health_source.dart';
import '../../data/sample_data.dart';
import '../../design/tokens.dart';
import '../../domain/condition_score.dart';
import '../../domain/focus_window.dart';
import '../../domain/health_days.dart';
import '../../domain/models.dart';
import '../../domain/now_task.dart';

/// 홈 화면이 그리는 데 필요한 값 묶음. 화면은 계산하지 않고 이것만 읽어요.
class HomeViewData {
  HomeViewData({
    required this.now,
    required this.examDate,
    required this.accent,
    required this.subjects,
    required this.tasks,
    required this.events,
    required this.studiedMinutes,
    required this.focusMinutesByHour,
    required this.weekProgress,
    required this.todayHealth,
    required this.condition,
    this.healthAccess = HealthAccess.granted,
    this.healthFailed = false,
  }) : focus = bestFocusWindow(focusMinutesByHour);

  factory HomeViewData.sample({SampleData? source, AccentColor accent = AccentColor.blue}) {
    final s = source ?? SampleData();
    return HomeViewData(
      now: s.today,
      examDate: s.examDate,
      accent: accent,
      subjects: s.subjects,
      tasks: s.tasks,
      events: s.events,
      studiedMinutes: s.studiedMinutes,
      focusMinutesByHour: s.focusMinutesByHour,
      weekProgress: s.weekProgress,
      todayHealth: s.todayHealth,
      condition: computeCondition(today: s.todayHealth, history: s.healthHistory),
    );
  }

  /// 실제 앱. 건강 값은 건강앱에서, 공부 쪽은 아직 예시 값이에요(4단계에서 바꿔요).
  ///
  /// [healthAccess]가 null이면 아직 확인 중이에요.
  factory HomeViewData.live({
    required DateTime now,
    required HealthAccess? healthAccess,
    bool healthFailed = false,
    HealthSnapshot? health,
    AccentColor accent = AccentColor.blue,
  }) {
    final s = SampleData(today: now);
    final h = health ?? const HealthSnapshot(today: DailyHealth(), history: []);
    return HomeViewData(
      now: now,
      examDate: s.examDate,
      accent: accent,
      subjects: s.subjects,
      tasks: s.tasks,
      events: s.events,
      studiedMinutes: s.studiedMinutes,
      focusMinutesByHour: s.focusMinutesByHour,
      weekProgress: s.weekProgress,
      todayHealth: h.today,
      condition: h.condition,
      healthAccess: healthAccess,
      healthFailed: healthFailed && health == null,
    );
  }

  final DateTime now;
  final DateTime examDate;
  final AccentColor accent;
  final List<Subject> subjects;
  final List<StudyTask> tasks;
  final List<CalendarEvent> events;
  final Map<String, int> studiedMinutes;
  final List<int> focusMinutesByHour;
  final List<double> weekProgress;
  final DailyHealth todayHealth;
  final ConditionResult condition;
  final FocusWindow? focus;
  final HealthAccess? healthAccess;

  /// 건강 기록을 읽다가 실패했고 보여 줄 값도 없어요.
  final bool healthFailed;

  /// 건강 값 대신 보여 줄 안내. null이면 값을 그대로 보여 줘요.
  String? get healthPrompt {
    if (healthFailed) return '다시 불러오기';
    return switch (healthAccess) {
      HealthAccess.granted => null,
      HealthAccess.needsPermission => '건강 앱 연결',
      HealthAccess.needsInstall => 'Health Connect 설치',
      HealthAccess.unsupported => '건강 앱 없음',
      null => '확인하는 중',
    };
  }

  /// 안내를 눌러서 할 수 있는 일이 있는지.
  bool get healthPromptTappable =>
      healthFailed || healthAccess == HealthAccess.needsPermission || healthAccess == HealthAccess.needsInstall;

  Subject subject(String id) => subjects.firstWhere((s) => s.id == id);

  /// 과목별 오늘 진행률(0~1).
  double progressOf(String subjectId) {
    final goal = subject(subjectId).dailyGoalMinutes;
    if (goal <= 0) return 1;
    return ((studiedMinutes[subjectId] ?? 0) / goal).clamp(0.0, 1.0);
  }

  Map<String, double> get progressBySubject => {for (final s in subjects) s.id: progressOf(s.id)};

  StudyTask? nowTask(List<StudyTask> currentTasks) =>
      pickNowTask(tasks: currentTasks, events: events, now: now, focus: focus, progressBySubject: progressBySubject);

  bool get nowIsFocusTime => focus?.containsHour(now.hour) ?? false;
}

/// "오늘 일정" 타일의 한 줄.
class AgendaEntry {
  const AgendaEntry.task(StudyTask this.task) : event = null;
  const AgendaEntry.event(CalendarEvent this.event) : task = null;

  final StudyTask? task;
  final CalendarEvent? event;

  DateTime? get time => task?.start ?? event?.start;
  bool get isEvent => event != null;
}

/// 남은 할 일과 캘린더 일정을 시간순으로. 과목을 고르면 그 과목 할 일만(완료 포함).
List<AgendaEntry> buildAgenda({
  required List<StudyTask> tasks,
  required List<CalendarEvent> events,
  String? subjectId,
}) {
  final List<AgendaEntry> entries;
  if (subjectId != null) {
    entries = [
      for (final t in tasks)
        if (t.subjectId == subjectId) AgendaEntry.task(t),
    ];
  } else {
    entries = [
      for (final t in tasks)
        if (!t.done) AgendaEntry.task(t),
      for (final e in events) AgendaEntry.event(e),
    ];
  }
  entries.sort((a, b) {
    final ta = a.time, tb = b.time;
    if (ta == null && tb == null) return 0;
    if (ta == null) return 1;
    if (tb == null) return -1;
    return ta.compareTo(tb);
  });
  return entries;
}
