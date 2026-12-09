import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../data/calendar/calendar_source.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/screen_parts.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../edit/habit_sheet.dart';
import '../edit/task_sheet.dart';
import '../home/widgets/week_strip.dart';
import 'day_actions.dart';
import 'day_timeline.dart';
import 'habit_box.dart';

/// 캘린더 탭: 이번 주에서 하루를 골라 휴대폰 캘린더 일정과 할 일을 시간순 타일로 보고, 할 일을 더하거나 고쳐요.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.controller, this.tabBar, this.onOpenChanges});

  final HomeController controller;
  final Widget? tabBar;

  /// 일정이 바뀐 할 일이 있을 때 캘린더 타일을 누르면 열어요.
  final VoidCallback? onOpenChanges;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late int _selectedDay = widget.controller.data.now.weekday - 1;

  /// 0이면 이번 주, 1이면 다음 주.
  int _week = 0;

  /// 고른 날을 정할 때의 오늘. 앱을 켜 둔 채 자정을 넘기면 새 오늘로 돌아가요.
  late DateTime _today = widget.controller.data.today;

  void _followToday(DateTime today) {
    if (today == _today) return;
    _today = today;
    _week = 0;
    _selectedDay = today.weekday - 1;
  }

  HomeController get _c => widget.controller;

  DateTime get _weekStart {
    final now = _c.data.now;
    return DateTime(now.year, now.month, now.day - (now.weekday - 1) + 7 * _week);
  }

  /// 다음 주로 가면 월요일을, 이번 주로 돌아오면 오늘을 골라요.
  void _switchWeek() => setState(() {
    _week = 1 - _week;
    _selectedDay = _week == 0 ? _c.data.now.weekday - 1 : 0;
  });

  DateTime get _selectedDate => DateTime(_weekStart.year, _weekStart.month, _weekStart.day + _selectedDay);

  Future<void> _addTask() async {
    final data = _c.data;
    final day = _selectedDate;
    final r = await showTaskSheet(
      context,
      subjects: data.subjects,
      events: data.linkableEventsOn(day),
      day: day,
      now: data.now,
    );
    if (r is Saved<TaskDraft>) await _c.saveTask(day: day, draft: r.value);
  }

  Future<void> _addHabit() async {
    final r = await showHabitSheet(context);
    if (r case Saved(:final value)) await _c.addHabit(value);
  }

  Future<void> _editHabit(Note habit) async {
    final r = await showHabitSheet(context, initial: habit);
    switch (r) {
      case Saved(:final value):
        await _c.renameHabit(habit, value);
      case Deleted():
        await _c.deleteHabit(habit.id);
      case null:
        break;
    }
  }

  /// 보류함 · 이번 주 할 일을 꺼낼 날: 고른 날(지난날을 골랐으면 오늘).
  DateTime get _pickDay {
    final today = _c.data.today;
    return _selectedDate.isBefore(today) ? today : _selectedDate;
  }

  Future<void> _editTask(StudyTask task) async {
    final data = _c.data;
    // 이번 주 할 일 · 보류함은 날을 정하지 않은 일이라, 시각을 정하면 꺼낼 날의 일이 돼요.
    final undated = task.state == TaskState.week || task.state == TaskState.held;
    final day = undated ? _pickDay : task.onDay ?? _selectedDate;
    final r = await showTaskSheet(
      context,
      subjects: data.subjects,
      initial: task,
      events: data.linkableEventsOn(day),
      day: day,
      now: data.now,
      timeNote: undated
          ? '시각을 고르면 ${Fmt.dayName(day, data.today)} 할 일이 돼요. '
                '없음이면 ${task.state == TaskState.held ? '보류함에' : '날을 정하지 않은 채로'} 남아요.'
          : null,
    );
    switch (r) {
      case Saved(:final value) when undated:
        await _c.saveUndatedTask(existing: task, day: day, draft: value);
      case Saved(:final value):
        await _c.saveTask(existing: task, day: day, draft: value);
      case Deleted():
        await _c.deleteTask(task.id);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final data = c.data;
    _followToday(data.today);
    final day = _selectedDate;
    final dayName = Fmt.dayName(day, data.today);
    final tasks = data.tasksOn(day);
    final events = data.eventsOn(day);
    final onChanges = data.changeCount > 0 ? widget.onOpenChanges : null;
    final pickDay = _pickDay;
    final pickName = Fmt.dayName(pickDay, data.today);
    final weekTasks = data.weekTasksOf(_weekStart);

    return Scaffold(
      backgroundColor: AppColors.background,
      // 탭 바를 직접 그릴 때(시안 비교)만 본문을 그 뒤까지 펼쳐요. 앱에서는 탭 껍데기(MainShell)가 맡아요.
      extendBody: widget.tabBar != null,
      bottomNavigationBar: widget.tabBar,
      body: CollapsingTitle(
        title: '캘린더',
        child: SafeArea(
          bottom: false,
          child: Builder(
            builder: (context) {
              return RefreshIndicator.adaptive(
                onRefresh: c.refresh,
                color: AppColors.strong,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.screenX,
                    12,
                    AppSpace.screenX,
                    24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ScreenTitle(
                        '캘린더',
                        trailing: _WeekSwitch(next: _week == 0, onTap: _switchWeek),
                      ),
                      const SizedBox(height: AppSpace.section),
                      // 주를 바꾸면 날짜 줄이 그 방향으로 밀려 넘어가요(다음 주는 오른쪽에서).
                      AnimatedSwitcher(
                        duration: Motion.of(context, Motion.medium),
                        switchInCurve: Motion.emphasized,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, a) {
                          final incoming = child.key == ValueKey(_week);
                          final from = (incoming ? 1 : -1) * (_week == 1 ? 0.3 : -0.3);
                          return FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                              position: Tween(begin: Offset(from, 0), end: Offset.zero).animate(a),
                              child: child,
                            ),
                          );
                        },
                        child: WeekStrip(
                          key: ValueKey(_week),
                          weekStart: _weekStart,
                          today: data.today,
                          counts: [
                            for (var i = 0; i < 7; i++)
                              () {
                                final ts = data.tasksOn(
                                  DateTime(_weekStart.year, _weekStart.month, _weekStart.day + i),
                                );
                                return DayCount(ts.where((t) => t.done).length, ts.length);
                              }(),
                          ],
                          selectedIndex: _selectedDay,
                          accent: data.accent.color,
                          onSelect: (i) => setState(() => _selectedDay = i),
                        ),
                      ),
                      const SizedBox(height: 10),
                      CaptureBar(onTap: () => openCapture(context, c, day)),
                      const SizedBox(height: AppSpace.section),
                      _DayBar(
                        title: '$dayName 일정',
                        detail: [
                          if (!dayName.contains('월 ')) '${day.month}월 ${day.day}일',
                          Fmt.weekday(day),
                          '할 일 ${tasks.where((t) => t.done).length}/${tasks.length}',
                          if (events.isNotEmpty) '일정 ${events.length}',
                        ].join(' · '),
                        access: data.calendarAccess,
                        weekEvents: data.events.where((e) => !e.fromApp).length,
                        changeCount: data.changeCount,
                        onCalendar: c.connectCalendar,
                        onChanges: onChanges,
                      ),
                      // 캘린더를 아직 안 불러왔거나 권한이 없을 때만 얇은 안내 줄을 보여요.
                      if (data.calendarAccess == CalendarAccess.notAsked ||
                          data.calendarAccess == CalendarAccess.denied) ...[
                        const SizedBox(height: 8),
                        _SlimRow(
                          icon: Icons.calendar_month_rounded,
                          label: data.calendarAccess == CalendarAccess.denied ? '캘린더 권한 켜기' : '캘린더 일정 불러오기',
                          onTap: c.connectCalendar,
                        ),
                      ],
                      if (data.remindersOff) ...[
                        const SizedBox(height: 8),
                        _SlimRow(
                          icon: Icons.notifications_off_outlined,
                          label: '알림이 꺼져 있어요. 눌러서 켜기',
                          alert: true,
                          onTap: c.turnOnReminders,
                        ),
                      ],
                      if (day == data.today && data.overdue.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        SlimAction(
                          icon: Icons.auto_fix_high_rounded,
                          label: '밀린 할 일 ${data.overdue.length}개 · 빈 시간에 다시 놓기',
                          strong: true,
                          onTap: () => replanNow(context, c),
                        ),
                      ],
                      const SizedBox(height: 6),
                      // 날짜를 고르면 시간표가 살짝 올라오며 바뀌고, 높이는 새 날에 맞춰 미끄러져요.
                      SmoothSize(
                        alignment: Alignment.topCenter,
                        child: AnimatedSwitcher(
                          duration: Motion.of(context, Motion.medium),
                          switchInCurve: Motion.emphasized,
                          switchOutCurve: Curves.easeIn,
                          layoutBuilder: (current, previous) => Stack(
                            alignment: Alignment.topCenter,
                            children: [
                              for (final p in previous) Positioned(top: 0, left: 0, right: 0, child: p),
                              ?current,
                            ],
                          ),
                          transitionBuilder: (child, a) => FadeTransition(
                            opacity: a,
                            child: SlideTransition(
                              position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(a),
                              child: child,
                            ),
                          ),
                          child: Padding(
                            key: ValueKey(_selectedDate),
                            padding: const EdgeInsets.only(top: 4),
                            child: DayTimeline(
                              day: day,
                              tasks: tasks,
                              events: events,
                              subjectOf: data.subjectOrNull,
                              now: day == data.today ? data.now : null,
                              onToggle: (t) => c.setTaskDone(t.id, !t.done),
                              onEdit: _editTask,
                              onAdd: _addTask,
                              notes: data.notesOn(day),
                              onEditEvent: (e) => editAppEvent(context, c, e),
                              onEditNote: (n) => editNote(context, c, n),
                            ),
                          ),
                        ),
                      ),
                      if (!day.isAfter(data.today)) ...[
                        const SizedBox(height: 8),
                        SlimAction(
                          icon: Icons.edit_note_rounded,
                          label: switch (data.reviewOn(day)) {
                            final r? => '회고 · ${r.body}',
                            null => '$dayName 돌아보기 · 한 일, 못 한 일, 한 줄',
                          },
                          onTap: () => openReview(context, c, day),
                        ),
                      ],
                      const SizedBox(height: AppSpace.section),
                      _WeekTasksBox(
                        title: _week == 0 ? '이번 주 할 일' : '다음 주 할 일',
                        tasks: weekTasks,
                        thisWeek: _weekStart,
                        dayName: pickName,
                        onToggle: (t) => c.toggleWeekTask(t.id),
                        onToDay: (t) => c.weekTaskToDay(t.id, pickDay),
                        onEdit: _editTask,
                        // 날짜 말은 오늘을 기준으로 읽어서, 고른 날과 상관없이 오늘을 넘겨요.
                        onAdd: () => openCapture(context, c, data.today, initialText: _week == 0 ? '이번 주 ' : '다음 주 '),
                      ),
                      // 주간 회고: 지난주에 못 한 일이 남아 있으면 정리하라고, 금요일부터는 이번 주를 돌아보라고 보여요.
                      if (_week == 0 && data.lastWeekUndone > 0) ...[
                        const SizedBox(height: 8),
                        SlimAction(
                          icon: Icons.history_rounded,
                          label: '지난주 못 한 일 ${data.lastWeekUndone}개 · 돌아보기',
                          onTap: () => openWeekReview(
                            context,
                            c,
                            DateTime(_weekStart.year, _weekStart.month, _weekStart.day - 7),
                          ),
                        ),
                      ],
                      if (_week == 0 &&
                          (data.today.weekday >= DateTime.friday || data.weekReviewOn(_weekStart) != null)) ...[
                        const SizedBox(height: 8),
                        SlimAction(
                          icon: Icons.edit_note_rounded,
                          label: switch (data.weekReviewOn(_weekStart)) {
                            final r? => '주간 회고 · ${r.body}',
                            null => '이번 주 돌아보기 · 한 일, 못 한 일, 한 줄',
                          },
                          onTap: () => openWeekReview(context, c, _weekStart),
                        ),
                      ],
                      // 습관(해빗 트래커)은 이번 주를 볼 때만. 아직 없으면 더하기 한 줄만 보여요.
                      if (_week == 0) ...[
                        const SizedBox(height: AppSpace.section),
                        if (data.habits.isEmpty)
                          SlimAction(
                            icon: Icons.check_circle_outline_rounded,
                            label: '습관 더하기 · 요일마다 한 날을 표시해요',
                            onTap: _addHabit,
                          )
                        else
                          HabitBox(
                            habits: data.habits,
                            weekStart: _weekStart,
                            today: data.today,
                            isDone: data.habitDone,
                            onToggle: (h, d) => c.toggleHabit(h.id, d),
                            onEdit: _editHabit,
                            onAdd: _addHabit,
                          ),
                      ],
                      if (_week == 0 && data.movedThisWeek.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.section),
                        _MovedWeek(tasks: data.movedThisWeek),
                      ],
                      if (data.held.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.section),
                        _HeldBox(
                          tasks: data.held,
                          dayName: pickName,
                          onUnhold: (t) => c.unholdTask(t.id, pickDay),
                          onEdit: _editTask,
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 머리 오른쪽의 "다음 주 ›" / "‹ 이번 주" 알약.
class _WeekSwitch extends StatelessWidget {
  const _WeekSwitch({required this.next, required this.onTap});

  /// true면 다음 주로 가는 알약이에요.
  final bool next;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = next ? '다음 주' : '이번 주';
    return Semantics(
      button: true,
      label: '$label 보기',
      excludeSemantics: true,
      // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
      onTap: onTap,
      child: Material(
        color: AppColors.tile,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!next) const Icon(Icons.chevron_left_rounded, size: 18, color: AppColors.ink),
                Text(label, style: AppType.text(13, weight: FontWeight.w700)),
                if (next) const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 고른 날 한 줄 요약과 휴대폰 캘린더 알약.
///
/// 캘린더는 한 번 불러오면 큰 타일이 필요 없어서(개발 메모) 작은 알약으로 줄였어요.
/// 일정이 바뀐 할 일이 있으면 알약이 빨갛게 바뀌고, 누르면 고르는 화면을 열어요.
class _DayBar extends StatelessWidget {
  const _DayBar({
    required this.title,
    required this.detail,
    required this.access,
    required this.weekEvents,
    required this.changeCount,
    required this.onCalendar,
    this.onChanges,
  });

  final String title;
  final String detail;
  final CalendarAccess? access;
  final int weekEvents;
  final int changeCount;
  final VoidCallback onCalendar;
  final VoidCallback? onChanges;

  @override
  Widget build(BuildContext context) {
    final Widget? pill;
    if (changeCount > 0) {
      pill = _Pill(
        label: '일정 변경 $changeCount',
        semantics: '캘린더 일정 변경 $changeCount개 확인하기',
        icon: Icons.update_rounded,
        alert: true,
        onTap: onChanges ?? onCalendar,
      );
    } else if (access == CalendarAccess.granted) {
      pill = _Pill(
        label: '캘린더',
        semantics: '휴대폰 캘린더 연결됨, 이번 주 일정 $weekEvents개, 다시 읽기',
        icon: Icons.event_available_rounded,
        onTap: onCalendar,
      );
    } else {
      pill = null;
    }
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: AppType.text(17, weight: FontWeight.w800),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                detail,
                style: AppType.text(12, color: AppColors.inkMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        if (pill != null) ...[const SizedBox(width: 8), pill],
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.semantics,
    required this.icon,
    required this.onTap,
    this.alert = false,
  });
  final String label;
  final String semantics;
  final IconData icon;
  final VoidCallback onTap;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final fg = alert ? AppColors.onStrong : AppColors.ink;
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: alert ? AppColors.alert : AppColors.tile,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: AppType.text(13, weight: FontWeight.w700, color: fg),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 얇은 안내 줄(캘린더 불러오기, 알림 켜기).
class _SlimRow extends StatelessWidget {
  const _SlimRow({required this.icon, required this.label, required this.onTap, this.alert = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final fg = alert ? AppColors.onStrong : AppColors.ink;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: alert ? AppColors.alert : AppColors.tile,
        shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(AppRadius.smallTile)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: fg),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: AppType.text(14, weight: FontWeight.w700, color: fg),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 20, color: fg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 주간 기록: 이번 주에 다른 날로 옮긴 할 일과 결과("수 → 목 | 완료").
class _MovedWeek extends StatelessWidget {
  const _MovedWeek({required this.tasks});
  final List<StudyTask> tasks;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('이번 주 옮긴 할 일', style: AppType.text(15, weight: FontWeight.w800)),
        ),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: ShapeDecoration(
            color: AppColors.tile,
            shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(AppRadius.smallTile)),
          ),
          child: Column(
            children: [
              for (var i = 0; i < tasks.length; i++) ...[
                if (i > 0)
                  const ColoredBox(
                    color: AppColors.background,
                    child: SizedBox(height: 1, width: double.infinity),
                  ),
                _MovedRow(task: tasks[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 이번 주 할 일(날을 정하지 않은 그 주의 일). 체크하거나, 고른 날로 꺼내 시간표에 올려요.
/// 이번 주 목록에는 지난주까지 못 한 일도 넘어와요(작은 "지난주" 표시).
class _WeekTasksBox extends StatelessWidget {
  const _WeekTasksBox({
    required this.title,
    required this.tasks,
    required this.thisWeek,
    required this.dayName,
    required this.onToggle,
    required this.onToDay,
    required this.onEdit,
    required this.onAdd,
  });
  final String title;
  final List<StudyTask> tasks;

  /// 보고 있는 주의 월요일. 이보다 앞선 날의 일은 지난주에서 넘어온 일이에요.
  final DateTime thisWeek;

  /// 꺼낼 날 이름("오늘", "내일", "12월 15일").
  final String dayName;
  final ValueChanged<StudyTask> onToggle;
  final ValueChanged<StudyTask> onToDay;
  final ValueChanged<StudyTask> onEdit;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final done = tasks.where((t) => t.done).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            tasks.isEmpty ? title : '$title $done/${tasks.length}',
            style: AppType.text(15, weight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 2),
        Text('날을 정하지 않은 일이에요. 하거나, 날을 골라 꺼내요.', style: AppType.text(13, color: AppColors.inkMuted)),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: ShapeDecoration(
            color: AppColors.tile,
            shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(AppRadius.smallTile)),
          ),
          child: Column(
            children: [
              for (final t in tasks) ...[
                _WeekTaskRow(
                  task: t,
                  carried: !t.done && t.onDay!.isBefore(thisWeek),
                  dayName: dayName,
                  onToggle: () => onToggle(t),
                  onToDay: () => onToDay(t),
                  onEdit: () => onEdit(t),
                ),
                const ColoredBox(
                  color: AppColors.background,
                  child: SizedBox(height: 1, width: double.infinity),
                ),
              ],
              Semantics(
                button: true,
                label: '$title 더하기',
                excludeSemantics: true,
                onTap: onAdd,
                child: InkWell(
                  onTap: onAdd,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          const Icon(Icons.add_rounded, size: 20, color: AppColors.inkMuted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$title 더하기',
                              style: AppType.text(14, weight: FontWeight.w600, color: AppColors.inkMuted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WeekTaskRow extends StatelessWidget {
  const _WeekTaskRow({
    required this.task,
    required this.carried,
    required this.dayName,
    required this.onToggle,
    required this.onToDay,
    required this.onEdit,
  });
  final StudyTask task;

  /// 지난주에서 넘어온 일.
  final bool carried;
  final String dayName;
  final VoidCallback onToggle;
  final VoidCallback onToDay;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final state = [task.done ? '완료' : '남음', if (carried) '지난주에서 넘어옴'].join(', ');
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: '${task.title}, $state, ${task.done ? '완료 취소' : '완료로 표시'}',
            excludeSemantics: true,
            onTap: onToggle,
            child: InkWell(
              onTap: onToggle,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  task.done ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 22,
                  color: task.done ? AppColors.ink : AppColors.inkFaint,
                ),
              ),
            ),
          ),
          Expanded(
            child: Semantics(
              button: true,
              label: '${task.title}, 이번 주 할 일, 고치기',
              excludeSemantics: true,
              onTap: onEdit,
              child: InkWell(
                onTap: onEdit,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 12, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.text(
                          14,
                          weight: FontWeight.w600,
                          color: task.done ? AppColors.inkMuted : AppColors.ink,
                        ).copyWith(decoration: task.done ? TextDecoration.lineThrough : null),
                      ),
                      if (carried) Text('지난주에서 넘어옴', style: AppType.text(12, color: AppColors.inkMuted)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (!task.done)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                button: true,
                label: '${task.title}, $dayName로 꺼내기',
                excludeSemantics: true,
                onTap: onToDay,
                child: Material(
                  color: AppColors.background,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: onToDay,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Text('$dayName로', maxLines: 1, style: AppType.text(14, weight: FontWeight.w700)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 보류함(불렛저널 <): 회고에서 보류한, 날짜를 정하지 않은 할 일. 고른 날로 꺼내요.
class _HeldBox extends StatelessWidget {
  const _HeldBox({required this.tasks, required this.dayName, required this.onUnhold, required this.onEdit});
  final List<StudyTask> tasks;

  /// 꺼낼 날 이름("오늘", "내일", "12월 15일").
  final String dayName;
  final ValueChanged<StudyTask> onUnhold;
  final ValueChanged<StudyTask> onEdit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('보류함 ${tasks.length}', style: AppType.text(15, weight: FontWeight.w800)),
        ),
        const SizedBox(height: 2),
        Text('날짜를 정하지 않은 할 일이에요. 날을 고르고 꺼내요.', style: AppType.text(13, color: AppColors.inkMuted)),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: ShapeDecoration(
            color: AppColors.tile,
            shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(AppRadius.smallTile)),
          ),
          child: Column(
            children: [
              for (var i = 0; i < tasks.length; i++) ...[
                if (i > 0)
                  const ColoredBox(
                    color: AppColors.background,
                    child: SizedBox(height: 1, width: double.infinity),
                  ),
                _HeldRow(
                  task: tasks[i],
                  dayName: dayName,
                  onUnhold: () => onUnhold(tasks[i]),
                  onEdit: () => onEdit(tasks[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _HeldRow extends StatelessWidget {
  const _HeldRow({required this.task, required this.dayName, required this.onUnhold, required this.onEdit});
  final StudyTask task;
  final String dayName;
  final VoidCallback onUnhold;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: '${task.title}, 보류, 고치기',
              excludeSemantics: true,
              onTap: onEdit,
              child: InkWell(
                onTap: onEdit,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 18,
                        child: Text(
                          '<',
                          style: AppType.text(15, weight: FontWeight.w800, color: AppColors.inkMuted),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.text(14, weight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Semantics(
              button: true,
              label: '${task.title}, $dayName로 꺼내기',
              excludeSemantics: true,
              onTap: onUnhold,
              child: Material(
                color: AppColors.background,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: onUnhold,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Text('$dayName로', maxLines: 1, style: AppType.text(14, weight: FontWeight.w700)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MovedRow extends StatelessWidget {
  const _MovedRow({required this.task});
  final StudyTask task;

  @override
  Widget build(BuildContext context) {
    final from = task.movedFrom!;
    final to = task.onDay ?? from;
    final result = task.done ? '완료' : '남음';
    return Semantics(
      container: true,
      label: '${task.title}, ${Fmt.weekday(from)}에서 ${Fmt.weekday(to)}로 옮김, $result',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.text(14, weight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Text(Fmt.moved(from, to), style: AppType.text(14, weight: FontWeight.w700)),
              Text('  |  ', style: AppType.text(14, color: AppColors.inkFaint)),
              Text(
                result,
                style: AppType.text(14, weight: FontWeight.w800, color: task.done ? AppColors.ink : AppColors.inkMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
