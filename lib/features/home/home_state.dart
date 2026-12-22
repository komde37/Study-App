import '../../data/calendar/calendar_source.dart';
import '../../data/health/health_source.dart';
import '../../data/sample_data.dart';
import '../../data/study/study_repository.dart';
import '../../design/tokens.dart';
import '../../domain/condition_score.dart';
import '../../domain/focus_window.dart';
import '../../domain/goal_nudge.dart';
import '../../domain/health_days.dart';
import '../../domain/models.dart';
import '../../domain/now_task.dart';
import '../../domain/replan.dart' as replan;
import '../../domain/study_stats.dart' as stats;

/// 홈 화면이 그리는 데 필요한 값 묶음. 화면은 계산하지 않고 이것만 읽어요.
class HomeViewData {
  HomeViewData({
    required this.now,
    required this.exam,
    required this.accent,
    required this.subjects,
    required this.tasks,
    required this.events,
    required this.studiedMinutes,
    required this.focusMinutesByHour,
    required this.todayHealth,
    required this.condition,
    this.healthAccess = HealthAccess.granted,
    this.healthFailed = false,
    this.running,
    this.editable = false,
    this.calendarAccess,
    this.changeCount = 0,
    this.todayGoalFactor = 1,
    this.goalNudge,
    this.remindersOff = false,
    this.notes = const [],
    this.held = const [],
    this.dropped = const [],
    this.weekTasks = const [],
    this.lastWeekUndone = 0,
    int? focusedMinutes,
  }) : focus = bestFocusWindow(focusMinutesByHour),
       focusedMinutes = focusedMinutes ?? studiedMinutes.values.fold(0, (a, b) => a + b);

  factory HomeViewData.sample({SampleData? source, AccentColor accent = AccentColor.blue}) {
    final s = source ?? SampleData();
    return HomeViewData(
      now: s.today,
      exam: ExamInfo(name: s.examName, date: s.examDate),
      accent: accent,
      subjects: s.subjects,
      tasks: s.tasks,
      events: s.events,
      studiedMinutes: s.studiedMinutes,
      focusMinutesByHour: s.focusMinutesByHour,
      todayHealth: s.todayHealth,
      condition: computeCondition(today: s.todayHealth, history: s.healthHistory),
    );
  }

  /// 실제 앱. 공부 쪽은 휴대폰 안 데이터베이스에서, 건강 값은 건강앱에서 와요.
  ///
  /// [healthAccess], [calendarAccess]가 null이면 아직 확인 중이에요.
  factory HomeViewData.live({
    required DateTime now,
    required StudyState study,
    required HealthAccess? healthAccess,
    bool healthFailed = false,
    HealthSnapshot? health,
    List<CalendarEvent> events = const [],
    CalendarAccess? calendarAccess,
    int changeCount = 0,
    bool remindersOff = false,
  }) {
    final h = health ?? const HealthSnapshot(today: DailyHealth(), history: []);
    final today = DateTime(now.year, now.month, now.day);
    return HomeViewData(
      now: now,
      exam: study.exam,
      accent: study.accent,
      subjects: study.subjects,
      tasks: study.tasks,
      held: study.held,
      dropped: study.dropped,
      weekTasks: study.weekTasks,
      lastWeekUndone: study.lastWeekUndone,
      // 앱에서 적은 일정도 고정 약속이라 시간표와 빈 시간 계산에 같이 넣어요.
      events: [...events, for (final n in study.notes) ?n.asEvent],
      notes: study.notes,
      studiedMinutes: stats.studiedMinutesOn(today, study.sessions, now),
      focusedMinutes: stats.focusedMinutesOn(today, study.sessions, now),
      focusMinutesByHour: stats.focusMinutesByHour(study.sessions, now),
      todayHealth: h.today,
      condition: h.condition,
      healthAccess: healthAccess,
      healthFailed: healthFailed && health == null,
      running: study.running,
      editable: true,
      calendarAccess: calendarAccess,
      changeCount: changeCount,
      todayGoalFactor: study.dailyGoalMinutes > 0 ? study.goalOn(today) / study.dailyGoalMinutes : 1,
      // 하루 집중 목표를 정했을 때만 물어봐요(목표가 없으면 늘리고 줄일 것도 없어요).
      goalNudge: study.suggestGoals && study.dailyGoalMinutes > 0 && !study.answeredNudgeOn(today)
          ? goalNudgeFor(h.condition.score)
          : null,
      remindersOff: remindersOff,
    );
  }

  final DateTime now;

  /// 시험을 아직 정하지 않았으면 null.
  final ExamInfo? exam;
  final AccentColor accent;
  final List<Subject> subjects;

  /// 진행 중인 할 일(이번 주와 다음 주). 보류 · 제외한 할 일은 [held] · [dropped]에 따로 있어요.
  final List<StudyTask> tasks;

  /// 보류함(날짜 없이 보류한 할 일).
  final List<StudyTask> held;

  /// 제외한 할 일(그날 회고에만 줄 그어 보여요).
  final List<StudyTask> dropped;

  /// 이번 주 · 다음 주 할 일(날을 정하지 않은 일). [weekTasksOf]로 주마다 나눠 봐요.
  final List<StudyTask> weekTasks;

  /// 지난주에 못 한(날이 있는) 할 일 수. 0보다 크면 캘린더 탭에 "지난주 돌아보기"가 보여요.
  final int lastWeekUndone;

  /// [weekStart](월요일) 주의 할 일. 이번 주에는 지난주까지 못 한 것도 넘어와요.
  List<StudyTask> weekTasksOf(DateTime weekStart) {
    final thisWeek = stats.weekStartOf(today);
    return [
      for (final t in weekTasks)
        if (t.onDay == weekStart || (weekStart == thisWeek && !t.done && t.onDay!.isBefore(thisWeek))) t,
    ];
  }

  /// 휴대폰 캘린더 일정과 앱에서 적은 일정([CalendarEvent.fromApp]).
  final List<CalendarEvent> events;

  /// 이번 주와 다음 주의 빠른 기록.
  final List<Note> notes;

  /// 오늘 분류별로 잰 분(분류 없이 잰 기록은 빠져요). 분류 목표 링에 써요.
  final Map<String, int> studiedMinutes;

  /// 오늘 타이머로 잰 분 전체(분류 없이 잰 것까지).
  final int focusedMinutes;
  final List<int> focusMinutesByHour;
  final DailyHealth todayHealth;
  final ConditionResult condition;
  final FocusWindow? focus;
  final HealthAccess? healthAccess;

  /// 지금 재고 있는 타이머.
  final StudySession? running;

  /// 할 일, 과목, 시험을 고칠 수 있는지. 시안 비교용 예시 데이터는 고칠 수 없어요.
  final bool editable;

  /// 휴대폰 캘린더를 읽을 수 있는지. 예시 데이터는 null이에요.
  final CalendarAccess? calendarAccess;

  /// 일정이 바뀌어서 옮길지 물어볼 할 일 수.
  final int changeCount;

  /// 오늘 과목 목표에 곱할 값. 컨디션 제안으로 오늘 목표를 늘리거나 줄였으면 1이 아니에요.
  final double todayGoalFactor;

  /// 아직 답하지 않은 컨디션 제안(오늘 목표 30분 늘리기·줄이기).
  final GoalNudge? goalNudge;

  /// 울릴 할 일 알림이 있는데 휴대폰 설정에서 알림이 꺼져 있어요.
  final bool remindersOff;

  /// 과목의 오늘 목표(분). 컨디션 제안을 반영해 비율대로 나눠요.
  int todayGoalOf(Subject s) => (s.dailyGoalMinutes * todayGoalFactor).round();

  /// 오늘 하루 목표(분).
  int get todayGoal => subjects.fold(0, (sum, s) => sum + todayGoalOf(s));

  /// "오늘 일정" 타일 아래에 보여 줄 캘린더 연결 안내. 연결됐거나 확인 중이면 null.
  String? get calendarPrompt => switch (calendarAccess) {
    CalendarAccess.notAsked => '캘린더 일정 불러오기',
    CalendarAccess.denied => '캘린더 권한 켜기',
    CalendarAccess.granted || null => null,
  };

  /// [day]와 겹치는 캘린더 일정.
  List<CalendarEvent> eventsOn(DateTime day) => [
    for (final e in events)
      if (e.touches(day)) e,
  ];

  /// [day]에 할 일을 붙일 수 있는 일정: 그날 시작하는 휴대폰 캘린더 일정만(종일 일정, 전날부터 이어지는 일정,
  /// 앱에서 적은 일정은 빼요).
  List<CalendarEvent> linkableEventsOn(DateTime day) => [
    for (final e in eventsOn(day))
      if (!e.allDay && !e.fromApp && e.start.year == day.year && e.start.month == day.month && e.start.day == day.day)
        e,
  ];

  /// [day]의 메모·생각, 그리고 시각 없이 적은 일정(시간표 아래 "메모"에 보여요).
  List<Note> notesOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return [
      for (final n in notes)
        if (n.day == d && n.kind.isEntry && n.asEvent == null) n,
    ];
  }

  /// [day]의 하루 회고.
  Note? reviewOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return notes.where((n) => n.kind == NoteKind.review && n.day == d).firstOrNull;
  }

  /// 습관(해빗 트래커), 만든 순서대로.
  List<Note> get habits => [
    for (final n in notes)
      if (n.kind == NoteKind.habit) n,
  ];

  /// [habitId] 습관을 [day]에 했는지(이번 주 · 다음 주).
  bool habitDone(String habitId, DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return notes.any((n) => n.kind == NoteKind.habitCheck && n.body == habitId && n.day == d);
  }

  /// [weekStart](월요일) 주의 주간 회고. 이번 주 · 다음 주와 지난주 것을 읽어 둬요.
  Note? weekReviewOn(DateTime weekStart) =>
      notes.where((n) => n.kind == NoteKind.weekReview && n.day == weekStart).firstOrNull;

  /// 앱에서 적은 일정의 원래 기록.
  Note? noteOfEvent(CalendarEvent e) =>
      e.fromApp ? notes.where((n) => '${Note.appEventPrefix}${n.id}' == e.id).firstOrNull : null;

  /// 오늘 "지금 할 일"일 수 있는 시간이 지났는데 안 한 할 일(다시 배치할 것). [isMissedNow]와 같은 기준.
  List<StudyTask> get overdue => replan.overdueToday(tasks, now, events: events);

  /// 이번 주에 다른 날로 옮긴 할 일(처음 날 순서). 주간 기록 "수 → 목 | 완료".
  List<StudyTask> get movedThisWeek {
    final start = stats.weekStartOf(now);
    final end = DateTime(start.year, start.month, start.day + 7);
    return [
      for (final t in tasks)
        if (t.movedFrom != null && !t.movedFrom!.isBefore(start) && t.movedFrom!.isBefore(end)) t,
    ]..sort((a, b) => a.movedFrom!.compareTo(b.movedFrom!));
  }

  DateTime get today => DateTime(now.year, now.month, now.day);

  /// [day]의 할 일. 데이터에는 이번 주 할 일이 다 들어 있어요.
  List<StudyTask> tasksOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return [
      for (final t in tasks)
        if (t.onDay == d) t,
    ];
  }

  /// [day]에 제외한 할 일.
  List<StudyTask> droppedOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return [
      for (final t in dropped)
        if (t.onDay == d) t,
    ];
  }

  /// 숨긴 과목의 할 일처럼 과목을 못 찾으면 null.
  /// 분류. 고르지 않았거나(null) 지운 분류면 null이에요.
  Subject? subjectOrNull(String? id) => id == null ? null : subjects.where((s) => s.id == id).firstOrNull;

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

  /// 분류별 오늘 진행률(0~1). 분류가 없거나(null) 지운 분류, 목표가 없는 분류는 1(다 한 것으로 봐요).
  double progressOf(String? subjectId) {
    final s = subjectOrNull(subjectId);
    if (s == null) return 1;
    final goal = todayGoalOf(s);
    if (goal <= 0) return 1;
    return ((studiedMinutes[subjectId] ?? 0) / goal).clamp(0.0, 1.0);
  }

  Map<String, double> get progressBySubject => {for (final s in subjects) s.id: progressOf(s.id)};

  StudyTask? nowTask(List<StudyTask> currentTasks) =>
      pickNowTask(tasks: currentTasks, events: events, now: now, focus: focus, progressBySubject: progressBySubject);

  /// 놓친 할 일인지(시작하고 30분이 지났거나 다음 일정이 시작됐는데 안 했어요). 지금 할 일 카드에 "지남"으로 보여요.
  bool isMissed(StudyTask task) => isMissedNow(task, tasks: tasks, events: events, now: now);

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
///
/// [now]를 주면(오늘을 볼 때) 이미 끝난 일정은 빼요. 남은 것부터 보이게요.
List<AgendaEntry> buildAgenda({
  required List<StudyTask> tasks,
  required List<CalendarEvent> events,
  String? subjectId,
  DateTime? now,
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
      for (final e in events)
        if (now == null || e.end.isAfter(now)) AgendaEntry.event(e),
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
