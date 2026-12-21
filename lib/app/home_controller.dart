import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../data/calendar/calendar_source.dart';
import 'account_controller.dart';
import '../data/calendar/schedule_scan.dart';
import '../data/health/health_source.dart';
import '../data/health/health_sync.dart';
import '../data/reminders/reminder_actions.dart';
import '../data/reminders/reminder_scheduler.dart';
import '../data/study/study_repository.dart';
import '../design/tokens.dart';
import '../domain/health_days.dart';
import '../domain/models.dart';
import '../domain/quick_capture.dart';
import '../domain/reminders.dart';
import '../domain/replan.dart' as replan;
import '../domain/schedule_changes.dart';
import '../domain/study_stats.dart' show weekStartOf;
import '../features/edit/subject_sheet.dart';
import '../features/edit/task_sheet.dart';
import '../features/home/home_state.dart';

/// 홈 화면에 보여 줄 값을 모으고, 건강앱·캘린더 연결과 할 일·과목·타이머 저장, 알림 예약을 맡아요.
class HomeController extends ChangeNotifier {
  HomeController({
    required this.health,
    required this.study,
    required this.calendar,
    required this.reminders,
    this.account,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now {
    // 다른 폰의 기록을 받아 오면 화면과 알림을 다시 맞춰요.
    account?.onPulled = () async {
      await _reloadStudy();
      await _replanReminders();
    };
    _rebuild();
  }

  final HealthSync health;
  final StudyRepository study;
  final CalendarSource calendar;
  final ReminderScheduler reminders;

  /// 계정 · 동기화 · AI. 서버 주소가 없는 빌드(그리고 대부분의 테스트)에서는 null이에요.
  final AccountController? account;
  final DateTime Function() clock;

  /// 할 일에 시각을 처음 정할 때 알림 권한을 한 번만 물어봐요.
  static const notifyAskedKey = 'notify.asked';

  /// 타이머가 이만큼 넘게 돌면 깜빡하고 안 끈 건 아닌지 물어봐요.
  static const longTimer = Duration(hours: 3);

  /// "계속 재기"로 답한 타이머와 그 시각("세션번호|시각"). 그 뒤로 [longTimer]가 더 지나면 다시 물어요.
  static const timerKeptKey = 'timer.kept';

  HealthAccess? _access;
  HealthSnapshot? _snapshot;
  bool _failed = false;
  CalendarAccess? _calendarAccess;
  List<CalendarEvent> _events = const [];
  List<ScheduleChange> _changes = const [];
  List<PlannedReminder>? _planned;
  bool _remindersOff = false;
  StudyState _study = const StudyState();
  bool _studyLoaded = false;
  Future<void>? _running;
  bool _again = false;
  Timer? _minuteTick;
  late HomeViewData _data;

  HomeViewData get data => _data;
  HealthAccess? get access => _access;

  /// 마지막으로 읽은 건강 기록(오늘 값과 지난 기록). 건강 화면의 "내 평소"에 써요.
  HealthSnapshot? get healthSnapshot => _snapshot;
  CalendarAccess? get calendarAccess => _calendarAccess;
  StudyState get studyState => _study;

  /// 일정이 바뀌어서 어떻게 할지 물어볼 할 일.
  List<ScheduleChange> get changes => _changes;

  /// 데이터베이스를 읽은 뒤에야 처음인지 알 수 있어요.
  bool get loaded => _studyLoaded;

  /// 공부 데이터를 다시 읽고, 건강앱 상태를 확인해서 읽을 수 있으면 다시 읽어요.
  ///
  /// 읽는 중에 또 부르면(권한 창에서 돌아올 때 등) 끝난 뒤 한 번 더 읽어서 마지막 상태를 놓치지 않아요.
  Future<void> refresh() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    // 앱을 다시 열 때마다 다른 폰에서 고친 것도 받아 와요.
    final a = account;
    if (a != null) {
      unawaited(a.requestSync());
      unawaited(a.loadQuota());
    }
    return _running = _refreshUntilSettled().whenComplete(() => _running = null);
  }

  Future<void> _refreshUntilSettled() async {
    do {
      _again = false;
      await _reloadStudy();
      await _refreshCalendar();
      await _replanReminders();
      await _refreshHealth();
    } while (_again);
  }

  Future<void> _refreshCalendar() async {
    try {
      _calendarAccess = await calendar.access();
      if (_calendarAccess == CalendarAccess.granted) {
        final scan = await scanSchedule(calendar: calendar, study: study, now: clock(), focus: _data.focus);
        _events = scan.events;
        _changes = scan.changes;
      } else {
        _events = const [];
        _changes = const [];
      }
    } catch (e, st) {
      // 읽지 못하면 마지막으로 읽은 일정을 그대로 보여 줘요.
      debugPrint('캘린더를 읽지 못했어요: $e\n$st');
    } finally {
      _rebuild();
    }
  }

  /// 가까운 3일치 할 일 알림을 다시 잡아요. 계획이 그대로면 건드리지 않아요.
  ///
  /// 울릴 알림이 있는데 휴대폰 설정에서 알림이 꺼져 있으면 캘린더 탭에 알려요.
  Future<void> _replanReminders() async {
    try {
      final planned = await planUpcomingReminders(study: study, subjects: _study.subjects, now: clock());
      // 켜졌는지 확인하다 실패해도 예약은 해요.
      final off = planned.isNotEmpty && await reminders.enabled().catchError((Object _) => null) == false;
      if (off != _remindersOff) {
        _remindersOff = off;
        _rebuild();
      }
      final last = _planned;
      if (last != null && listEquals(last, planned)) return;
      await reminders.replaceAll(planned);
      _planned = planned;
    } catch (e, st) {
      debugPrint('알림을 예약하지 못했어요: $e\n$st');
    }
  }

  /// "알림이 꺼져 있어요"를 눌렀을 때. 아직 물어본 적이 없으면 권한 창을 띄우고,
  /// 이미 거절했으면 앱 설정 화면을 열어요(돌아오면 앱이 다시 읽어요).
  Future<void> turnOnReminders() async {
    try {
      if (await study.setting(notifyAskedKey) == null) {
        await _askNotifyOnce();
        await _replanReminders();
      } else {
        await calendar.openSettings();
      }
    } catch (e) {
      debugPrint('알림을 켜지 못했어요: $e');
    }
  }

  Future<void> _refreshHealth() async {
    try {
      _access = await health.source.access();
      if (_access == HealthAccess.granted) {
        // 저장해 둔 값을 먼저 보여 주고, 건강앱에서 새로 읽어 바꿔요.
        if (_snapshot == null) {
          _snapshot = await health.cached(clock());
          if (_snapshot != null) _rebuild();
        }
        _snapshot = await health.sync(clock());
      } else {
        _snapshot = null;
      }
      _failed = false;
    } catch (e, st) {
      // 읽지 못해도 앱은 계속 써요. 마지막으로 읽은 값이 있으면 그대로 둬요.
      _failed = true;
      debugPrint('건강 기록을 읽지 못했어요: $e\n$st');
    } finally {
      _rebuild();
    }
  }

  Future<void> _reloadStudy() async {
    _study = await study.load(clock());
    _timerKept = _study.running == null ? null : _parseKept(await study.setting(timerKeptKey));
    _studyLoaded = true;
    _rebuild();
  }

  (int, DateTime)? _timerKept;

  static (int, DateTime)? _parseKept(String? v) {
    final parts = v?.split('|');
    if (parts == null || parts.length != 2) return null;
    final id = int.tryParse(parts[0]), at = DateTime.tryParse(parts[1]);
    return id == null || at == null ? null : (id, at);
  }

  /// [longTimer] 넘게 돌고 있는 타이머. "계속 재기"로 답했으면 그때부터 다시 세요. 물을 게 없으면 null.
  StudySession? get longRunningTimer {
    final r = _study.running;
    if (r == null) return null;
    final kept = _timerKept;
    final since = kept != null && kept.$1 == r.id ? kept.$2 : r.start;
    return clock().difference(since) >= longTimer ? r : null;
  }

  /// 오래 켜진 타이머를 그대로 계속 재요. [longTimer]가 더 지나면 다시 물어요.
  Future<void> keepTimer() async {
    final r = _study.running;
    if (r == null) return;
    await study.setSetting(timerKeptKey, '${r.id}|${clock().toIso8601String()}');
    await _reloadStudy();
  }

  /// 깜빡하고 안 끈 타이머를 [end]에 멈춘 걸로 기록해요. 지금보다 뒤면 지금 멈춰요.
  Future<void> stopTimerAt(DateTime end) {
    final now = clock();
    return _change(() => study.stopTimer(end.isAfter(now) ? now : end));
  }

  bool _onScreen = false;

  /// 앱이 화면에 보이는지. 앱 화면이 켜고 꺼요.
  ///
  /// 보이는 동안 1분마다 "지금 할 일", 과목 링, 주간 링을 새로 계산하고,
  /// 그사이 자정을 넘겼으면 새 날짜로 다시 읽어요. 안 보일 때는 쉬어요(돌아오면 다시 읽어요).
  void setOnScreen(bool on) {
    _onScreen = on;
    _syncMinuteTick();
  }

  void _syncMinuteTick() {
    if (!_onScreen) {
      _minuteTick?.cancel();
      _minuteTick = null;
    } else {
      _minuteTick ??= Timer.periodic(const Duration(minutes: 1), (_) => _onMinute());
    }
  }

  void _onMinute() {
    if (_studyLoaded && _dayOf(clock()) != _data.today) {
      refresh();
    } else {
      _rebuild();
    }
  }

  /// 컨디션이나 건강 타일을 눌렀을 때. 상태에 맞게 연결하거나 다시 읽어요.
  Future<void> connect() async {
    switch (_access) {
      case HealthAccess.needsInstall:
        await health.source.openInstall();
      case HealthAccess.needsPermission:
        try {
          _access = await health.source.requestAccess();
        } catch (e) {
          debugPrint('건강 권한을 요청하지 못했어요: $e');
        }
        await refresh();
      case HealthAccess.granted:
      case null:
        await refresh();
      case HealthAccess.unsupported:
        break;
    }
  }

  /// 건강 탭 "연결 확인": 오늘 포함 29일을 처음부터 다시 읽고, 허용한 항목과 넘어온 기록을 돌려줘요.
  /// 읽지 못하면 그 오류를 그대로 던져요(확인 창이 보여 줘요).
  Future<HealthCheck> checkHealth() async {
    try {
      final result = await health.check(clock());
      _snapshot = result.snapshot;
      _failed = false;
      return result;
    } finally {
      _rebuild();
    }
  }

  /// "연결 확인"에서 빠진 항목을 허용해 달라고 묻고, 다시 확인해요.
  Future<HealthCheck> allowMissingHealthItems() async {
    try {
      _access = await health.source.requestAccess();
    } catch (e) {
      debugPrint('건강 권한을 요청하지 못했어요: $e');
    }
    return checkHealth();
  }

  /// 건강 기록 읽기에 동의했는지. 아직이면 권한을 묻기 전에 동의 창을 먼저 보여 줘요.
  bool get healthConsent => _study.healthConsent;

  /// 동의 창에서 "동의하고 연결하기"를 눌렀을 때. 동의한 날을 저장하고 연결해요.
  Future<void> agreeToHealthAndConnect() async {
    await study.setHealthConsent(clock());
    await _reloadStudy();
    await connect();
  }

  /// 건강앱 연결 끊기. 저장해 둔 하루 요약과 동의도 지워요. iOS는 false라서 설정 앱으로 안내해요.
  Future<bool> disconnectHealth() async {
    var done = false;
    try {
      done = await health.source.disconnect();
      if (done) {
        await health.store.clear();
        await study.setHealthConsent(null);
        _snapshot = null;
      }
    } catch (e) {
      debugPrint('건강앱 연결을 끊지 못했어요: $e');
    }
    await refresh();
    return done;
  }

  /// "캘린더 연결"을 눌렀을 때. 처음이면 권한 창, 거절했으면 설정 화면을 열어요.
  Future<void> connectCalendar() async {
    switch (_calendarAccess) {
      case CalendarAccess.notAsked:
        try {
          _calendarAccess = await calendar.requestAccess();
        } catch (e) {
          debugPrint('캘린더 권한을 요청하지 못했어요: $e');
        }
        await refresh();
      case CalendarAccess.denied:
        // 설정에서 돌아오면 앱이 다시 열리면서 새로 읽어요.
        await calendar.openSettings();
      case CalendarAccess.granted:
      case null:
        await refresh();
    }
  }

  /// 일정 변경 화면에서 고른 대로 바꿔요. [choices]에 없는 할 일은 기본으로 골라 둔 것을 따라요.
  Future<void> applyChanges(Map<String, ChangeChoice> choices) async {
    for (final c in _changes) {
      final choice = choices[c.task.id] ?? c.choices.first;
      final t = c.task;
      switch ((c, choice)) {
        case (EventMoved(:final event, :final followStart), ChangeChoice.follow):
          await study.updateTask(t.copyWith(start: followStart, day: _dayOf(followStart), link: EventLink.to(event)));
        case (EventMoved(:final nextDayStart?), ChangeChoice.nextDay):
          await study.updateTask(t.copyWith(start: nextDayStart, day: _dayOf(nextDayStart), clearLink: true));
        case (EventMoved(:final event), ChangeChoice.keep):
          // 시각은 그대로, 옮겨진 일정에 다시 붙여요. 다음부터는 새 시각 기준으로 비교해요.
          await study.updateTask(t.copyWith(link: EventLink.to(event)));
        case (EventGone(), ChangeChoice.delete):
          await study.deleteTask(t.id);
        case (EventGone(), _):
          await study.updateTask(t.copyWith(clearLink: true));
        case (EventMoved(), _):
          break;
      }
    }
    _changes = const [];
    await refresh();
  }

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  // 공부 데이터 고치기. 저장한 뒤 다시 읽어서 화면에 반영해요.

  Future<void> _change(Future<void> Function() action) async {
    await action();
    await _reloadStudy();
    await _replanReminders();
    // 로그인했으면 고친 것을 서버에도 올려요(기다리지 않아요).
    final a = account;
    if (a != null) unawaited(a.requestSync());
  }

  Future<void> setTaskDone(String id, bool done) => _change(() => study.setTaskDone(id, done));

  Future<void> saveTask({StudyTask? existing, required DateTime day, required TaskDraft draft}) async {
    final time = draft.time;
    final start = time == null ? null : DateTime(day.year, day.month, day.day, time.hour, time.minute);
    // 일정 연결은 시작 시각과의 차이로 따라가서, 시각이 없으면 연결도 없어요.
    final link = start == null ? null : draft.link;
    await _change(() async {
      if (existing == null) {
        await study.addTask(subjectId: draft.subjectId, title: draft.title, day: day, start: start, link: link);
      } else {
        await study.updateTask(
          existing.copyWith(
            title: draft.title,
            subjectId: draft.subjectId,
            clearSubject: draft.subjectId == null,
            start: start,
            clearStart: start == null,
            link: link,
            clearLink: link == null,
          ),
        );
      }
    });
    if (start != null && await _askNotifyOnce()) await _replanReminders();
  }

  /// 처음 한 번만 알림 권한을 물어요. 물어봤으면 true.
  Future<bool> _askNotifyOnce() async {
    try {
      if (await study.setting(notifyAskedKey) != null) return false;
      await study.setSetting(notifyAskedKey, '1');
      await reminders.requestPermission();
      return true;
    } catch (e) {
      debugPrint('알림 권한을 묻지 못했어요: $e');
      return false;
    }
  }

  Future<void> deleteTask(String id) => _change(() => study.deleteTask(id));

  StudyTask? _anyTask(String id) =>
      [...data.tasks, ...data.held, ...data.dropped, ...data.weekTasks].where((t) => t.id == id).firstOrNull;

  /// 이번 주 할 일 체크. 지난주에서 넘어온 일을 끝내면 이번 주 일로 옮겨서 이번 주 목록에 완료로 남겨요.
  Future<void> toggleWeekTask(String id) async {
    final t = _anyTask(id);
    final day = t?.onDay;
    if (t == null || day == null) return;
    final thisWeek = weekStartOf(data.today);
    if (!t.done && day.isBefore(thisWeek)) {
      await _change(() => study.updateTask(t.copyWith(day: thisWeek, done: true)));
    } else {
      await _change(() => study.setTaskDone(id, !t.done));
    }
  }

  /// 이번 주 할 일을 [day]의 할 일로(시간 없이). 시간표 · 지금 할 일에 올라가요.
  Future<void> weekTaskToDay(String id, DateTime day) async {
    final t = _anyTask(id);
    if (t == null) return;
    await _change(() => study.updateTask(t.copyWith(day: day, clearStart: true, state: TaskState.open)));
  }

  /// 날을 정하지 않은 할 일(이번 주 할 일 · 보류함) 고치기. 시각을 정하지 않으면 그대로 남고,
  /// 시각을 정하면 [day]의 그 시각 할 일로 꺼내요(알림도 잡아요). 보류함에서 다른 날로 꺼내면 처음 날을 기억해요.
  Future<void> saveUndatedTask({required StudyTask existing, required DateTime day, required TaskDraft draft}) async {
    final base = existing.copyWith(
      title: draft.title,
      subjectId: draft.subjectId,
      clearSubject: draft.subjectId == null,
    );
    final time = draft.time;
    if (time == null) {
      await _change(() => study.updateTask(base));
      return;
    }
    final start = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    final link = draft.link;
    final placed = existing.state == TaskState.held
        ? base.moveTo(day: day, start: start)
        : base.copyWith(day: day, start: start);
    await _change(() => study.updateTask(placed.copyWith(link: link, clearLink: link == null, state: TaskState.open)));
    if (await _askNotifyOnce()) await _replanReminders();
  }

  // 주간 회고: 지난주 할 일처럼 화면에 읽어 두지 않은 할 일도 다뤄서, ID가 아니라 읽어 온 할 일을 받아요.

  /// [weekStart](월요일) 주의 할 일(주간 회고용). 날이 있는 할 일 · 이번 주 할 일 · 제외한 할 일.
  Future<List<StudyTask>> tasksOfWeek(DateTime weekStart) => study.tasksOfWeek(weekStart);

  /// 다음 주로(>): [weekStart] 주의 날을 정하지 않은 할 일이 돼요(시각 · 일정 연결은 비워요, 알림도 빠져요).
  Future<void> moveToWeek(List<StudyTask> tasks, DateTime weekStart) async {
    if (tasks.isEmpty) return;
    await _change(
      () => study.updateTasks([
        for (final t in tasks)
          t.copyWith(day: weekStart, clearStart: true, clearLink: true, state: TaskState.week, done: false),
      ]),
    );
  }

  /// 할 일의 상태를 바꿔요(주간 회고의 보류 · 제외).
  Future<void> setTaskState(StudyTask task, TaskState state) =>
      _change(() => study.updateTask(task.copyWith(state: state)));

  /// 주간 회고에서 정한 것을 되돌려요: 읽어 온 그대로 다시 저장해요.
  Future<void> restoreTask(StudyTask task) => _change(() => study.updateTask(task));

  Future<void> setWeekReview(DateTime weekStart, String text) => _change(() => study.setWeekReview(weekStart, text));

  // 습관(해빗 트래커)

  Future<void> addHabit(String name) async {
    if (name.trim().isEmpty) return;
    await _change(() => study.addHabit(name.trim(), data.today));
  }

  Future<void> renameHabit(Note habit, String name) async {
    if (name.trim().isEmpty) return;
    await _change(() => study.updateNote(Note(id: habit.id, day: habit.day, kind: NoteKind.habit, body: name.trim())));
  }

  Future<void> deleteHabit(String id) => _change(() => study.deleteHabit(id));

  /// 습관 칸 누르기: 그날 했다고 표시하거나 지워요. 아직 오지 않은 날은 그대로예요.
  Future<void> toggleHabit(String habitId, DateTime day) async {
    if (day.isAfter(data.today)) return;
    await _change(() => study.setHabitDone(habitId, day, !data.habitDone(habitId, day)));
  }

  /// 보류(<): 날짜를 정하지 않고 보류함에 넣어요. 시간표 · 알림 · 지금 할 일에서 빠져요.
  Future<void> holdTask(String id) async {
    final t = _anyTask(id);
    if (t == null) return;
    await _change(() => study.updateTask(t.copyWith(state: TaskState.held)));
  }

  /// 제외(–): 하지 않기로 해요. 지우지 않고 그날 회고에 줄 그어 남아요.
  Future<void> dropTask(String id) async {
    final t = _anyTask(id);
    if (t == null) return;
    await _change(() => study.updateTask(t.copyWith(state: TaskState.dropped)));
  }

  /// 제외를 되돌려요(그날 그 시각 그대로).
  Future<void> undoDrop(String id) async {
    final t = _anyTask(id);
    if (t == null) return;
    await _change(() => study.updateTask(t.copyWith(state: TaskState.open)));
  }

  /// 보류함에서 [day]로 꺼내요. 시간은 비우고, 다른 날이면 처음 날을 기억해요(주간 기록 "수 → 금").
  Future<void> unholdTask(String id, DateTime day) async {
    final t = _anyTask(id);
    if (t == null) return;
    await _change(() => study.updateTask(t.moveTo(day: day).copyWith(state: TaskState.open)));
  }

  /// 할 일을 [by]만큼 뒤로 미뤄요(홈 "지금 할 일"의 미루기). 시각이 없는 할 일은 그대로예요.
  /// 일정에 붙은 할 일은 일정과의 차이만 늘어나고 연결은 그대로예요. 그날 23:59를 넘기지 않아요.
  Future<void> postponeTask(String id, {Duration by = const Duration(minutes: 30)}) async {
    final task = data.tasks.where((t) => t.id == id).firstOrNull;
    final start = task?.start;
    if (task == null || start == null) return;
    final latest = DateTime(start.year, start.month, start.day, 23, 59);
    final next = start.add(by).isAfter(latest) ? latest : start.add(by);
    if (!next.isAfter(start)) return;
    await _change(() => study.updateTask(task.copyWith(start: next)));
  }

  /// 연기: 다음 날, 원래 시각에 가장 가까운 빈 시간으로(고정 약속과 다른 할 일을 피해요). 알림도 다시 잡아요.
  Future<replan.TaskMove?> postponeToNextDay(String id) async {
    final task = data.tasks.where((t) => t.id == id).firstOrNull;
    if (task == null) return null;
    final move = replan.postponeToNextDay(task, now: clock(), events: data.events, tasks: data.tasks);
    await _change(() => study.updateTask(move.moved));
    return move;
  }

  /// 연기할 때 갈 자리(미리 보여 주기용, 저장하지 않아요).
  replan.TaskMove? previewPostpone(String id) {
    final task = data.tasks.where((t) => t.id == id).firstOrNull;
    if (task == null) return null;
    return replan.postponeToNextDay(task, now: clock(), events: data.events, tasks: data.tasks);
  }

  /// 남은 일 다시 배치: 오늘 밀린 할 일을 지금 이후의 빈 시간에(모자라면 내일로). 캘린더 일정은 그대로예요.
  Future<List<replan.TaskMove>> replanRemaining() async {
    final moves = replan.replanRemaining(now: clock(), tasks: data.tasks, events: data.events);
    if (moves.isNotEmpty) await _change(() => study.updateTasks([for (final m in moves) m.moved]));
    return moves;
  }

  /// [day]에 못 한 일을 모두 다음 날로(하루 회고).
  Future<List<replan.TaskMove>> postponeUndone(DateTime day) async {
    final late = [
      for (final t in data.tasksOn(day))
        if (!t.done) t,
    ];
    final moves = replan.postponeAll(late, now: clock(), events: data.events, tasks: data.tasks);
    if (moves.isNotEmpty) await _change(() => study.updateTasks([for (final m in moves) m.moved]));
    return moves;
  }

  /// 알림 버튼(시작 · 연기 · 완료)을 앱이 켜져 있을 때 눌렀거나, 시작 버튼으로 앱을 열었을 때.
  /// 앱이 꺼져 있을 때와 같은 규칙([applyReminderAction])으로 처리하고 화면을 새로 읽어요.
  Future<void> handleReminderAction(ReminderAction action, String taskId, [String? reply]) async {
    try {
      await applyReminderAction(
        action: action,
        taskId: taskId,
        study: study,
        calendar: calendar,
        reminders: reminders,
        now: clock(),
        reply: reply,
      );
    } catch (e, st) {
      debugPrint('알림 버튼을 처리하지 못했어요: $e\n$st');
    }
    // 알림을 방금 다시 잡았으니 다음 계획과 비교할 기준도 새로 잡아요.
    _planned = null;
    await refresh();
  }

  /// 옮긴 것을 되돌려요(옮기기 전 모습으로).
  Future<void> undoMoves(List<replan.TaskMove> moves) =>
      _change(() => study.updateTasks([for (final m in moves) m.task]));

  // 빠른 기록

  /// 입력창 하나로 적은 한 줄을 [kind]로 저장해요. 할 일은 [subjectId] 과목으로.
  /// 빠르게 적기 한 줄을 저장해요. 할 일의 분류는 [subjectId](적기 창에서 정한 값, null이면 분류 없이)예요.
  Future<void> saveCapture(Capture c, {required CaptureKind kind, String? subjectId}) async {
    final text = c.text.trim();
    if (text.isEmpty) return;
    switch (kind) {
      case CaptureKind.task when c.week:
        // "이번 주 · 다음 주": 날을 정하지 않은 그 주의 할 일(캘린더 탭 "이번 주 할 일").
        await _change(() => study.addTask(subjectId: subjectId, title: text, day: c.day, state: TaskState.week));
      case CaptureKind.task:
        await _change(() => study.addTask(subjectId: subjectId, title: text, day: c.day, start: c.start));
        if (c.start != null && await _askNotifyOnce()) await _replanReminders();
      case CaptureKind.event:
        final start = c.start;
        await _change(
          () => study.addNote(
            kind: NoteKind.event,
            day: c.day,
            body: text,
            start: start,
            end: start == null ? null : (c.end ?? start.add(const Duration(hours: 1))),
          ),
        );
      case CaptureKind.note:
        await _change(() => study.addNote(kind: NoteKind.note, day: c.day, body: text));
      case CaptureKind.idea:
        await _change(() => study.addNote(kind: NoteKind.idea, day: c.day, body: text));
    }
  }

  Future<void> updateNote(Note n) => _change(() => study.updateNote(n));

  Future<void> deleteNote(String id) => _change(() => study.deleteNote(id));

  /// 하루 회고 한 줄. 비우면 지워요.
  Future<void> setReview(DateTime day, String text) => _change(() => study.setReview(day, text));

  Future<void> saveSubject({Subject? existing, required SubjectDraft draft}) => _change(() async {
    if (existing == null) {
      await study.addSubject(
        name: draft.name,
        paletteIndex: draft.paletteIndex,
        dailyGoalMinutes: draft.dailyGoalMinutes,
      );
    } else {
      await study.updateSubject(
        existing.copyWith(name: draft.name, paletteIndex: draft.paletteIndex, dailyGoalMinutes: draft.dailyGoalMinutes),
      );
    }
  });

  Future<void> deleteSubject(String id) => _change(() async {
    if (_study.running?.subjectId == id) await study.stopTimer(clock());
    await study.archiveSubject(id);
  });

  Future<void> saveExam(ExamInfo exam) => _change(() => study.setExam(exam.name, exam.date));

  Future<void> clearExam() => _change(study.clearExam);

  /// 컨디션 제안에 답해요. 받아들이면 오늘 하루 목표만 30분 늘리거나 줄여요.
  Future<void> answerGoalNudge({required bool accept}) async {
    final nudge = _data.goalNudge;
    if (nudge == null) return;
    await _change(() => study.setGoalAdjust(_data.today, accept ? nudge.minutes : 0));
  }

  Future<void> setSuggestGoals(bool on) => _change(() => study.setSuggestGoals(on));

  Future<void> setAccent(AccentColor accent) => _change(() => study.setAccent(accent));

  /// 타이머 시작. 분류 없는 할 일이면 [subjectId]는 null이에요.
  Future<void> startTimer({String? subjectId, String? taskId}) =>
      _change(() => study.startTimer(subjectId: subjectId, taskId: taskId, now: clock()));

  Future<void> stopTimer() => _change(() => study.stopTimer(clock()));

  /// 타이머 탭 "오늘 기록"에서 잘못 잰 기록을 지워요.
  Future<void> deleteSession(int id) => _change(() => study.deleteSession(id));

  /// 처음 화면에서 고른 시험과 과목을 한 번에 저장해요.
  void _rebuild() {
    _data = HomeViewData.live(
      now: clock(),
      study: _study,
      healthAccess: _access,
      healthFailed: _failed,
      health: _snapshot,
      events: _events,
      calendarAccess: _calendarAccess,
      changeCount: _changes.length,
      remindersOff: _remindersOff,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _minuteTick?.cancel();
    super.dispose();
  }
}
