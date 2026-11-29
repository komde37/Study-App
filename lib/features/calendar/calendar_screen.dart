import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../data/calendar/calendar_source.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/progress_ring.dart';
import '../../design/widgets/screen_parts.dart';
import '../../design/widgets/sheet.dart';
import '../../design/widgets/square_tile.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../edit/subject_sheet.dart';
import '../edit/task_sheet.dart';
import '../home/widgets/week_strip.dart';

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
    if (data.subjects.isEmpty) {
      final r = await showSubjectSheet(context);
      if (r is Saved<SubjectDraft>) await _c.saveSubject(draft: r.value);
      return;
    }
    final day = _selectedDate;
    final r = await showTaskSheet(context, subjects: data.subjects, events: data.linkableEventsOn(day));
    if (r is Saved<TaskDraft>) await _c.saveTask(day: day, draft: r.value);
  }

  Future<void> _editTask(StudyTask task) async {
    final data = _c.data;
    final day = task.onDay ?? _selectedDate;
    final r = await showTaskSheet(context, subjects: data.subjects, initial: task, events: data.linkableEventsOn(day));
    switch (r) {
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
    // 화면 폭에서 바로 구해요(페이지를 LayoutBuilder로 감싸면 움직이는 위젯 때문에 매 프레임 다시 배치돼요).
    final grid = TileGrid.of(context);
    final c = _c;
    final data = c.data;
    _followToday(data.today);
    final day = _selectedDate;
    final dayName = Fmt.dayName(day, data.today);
    final tasks = data.tasksOn(day);
    final events = data.eventsOn(day);
    final timed = <_Entry>[
      for (final t in tasks)
        if (t.start != null) _Entry.task(t),
      for (final e in events)
        if (!e.allDay) _Entry.event(e),
    ]..sort((a, b) => a.time!.compareTo(b.time!));
    final untimed = <_Entry>[
      for (final e in events)
        if (e.allDay) _Entry.event(e),
      for (final t in tasks)
        if (t.start == null) _Entry.task(t),
    ];
    final onChanges = data.changeCount > 0 ? widget.onOpenChanges : null;
    // 다음 주는 아직 공부 기록이 없어서 링이 비어 있어요.
    final progress = _week == 0 ? data.weekProgress : List.filled(7, 0.0);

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
              Widget tile(_Entry e) => _EntryTile(
                size: grid.small,
                entry: e,
                day: _selectedDate,
                subject: e.task == null ? null : data.subjectOrNull(e.task!.subjectId),
                onTap: e.task == null ? null : () => _editTask(e.task!),
                onLongPress: e.task == null ? null : () => c.setTaskDone(e.task!.id, !e.task!.done),
              );
              final add = AddTile(size: grid.small, label: '할 일 추가', onTap: _addTask);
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
                          progress: progress,
                          selectedIndex: _selectedDay,
                          accent: data.accent.color,
                          onSelect: (i) => setState(() => _selectedDay = i),
                        ),
                      ),
                      const SizedBox(height: AppSpace.section),
                      TileRow(
                        children: [
                          _DayTile(
                            size: grid.big,
                            name: dayName,
                            date: day,
                            done: tasks.where((t) => t.done).length,
                            total: tasks.length,
                            events: events.length,
                            progress: _selectedDay < progress.length ? progress[_selectedDay] : 0,
                            accent: data.accent.color,
                          ),
                          _CalendarLinkTile(
                            size: grid.big,
                            access: data.calendarAccess,
                            weekEvents: data.events.length,
                            changeCount: data.changeCount,
                            onTap: onChanges ?? c.connectCalendar,
                          ),
                        ],
                      ),
                      if (data.remindersOff) ...[
                        const SizedBox(height: AppSpace.gap),
                        TileRow(
                          fill: 2,
                          slot: grid.big,
                          children: [
                            NoteTile(
                              size: grid.big,
                              icon: Icons.notifications_off_outlined,
                              title: '알림이 꺼져 있어요',
                              body: '할 일 알림이 울리지 않아요. 눌러서 켜 주세요.',
                              alert: true,
                              onTap: c.turnOnReminders,
                            ),
                          ],
                        ),
                      ],
                      // 날짜를 고르면 시간표가 살짝 올라오며 바뀌고, 높이는 새 날에 맞춰 미끄러져요.
                      AnimatedSize(
                        duration: Motion.of(context, Motion.medium),
                        curve: Motion.emphasized,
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
                          child: Column(
                            key: ValueKey(_selectedDate),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SectionLabel('$dayName 시간표'),
                              TileWrap(
                                perRow: 4,
                                slot: grid.small,
                                children: [for (final e in timed) tile(e), if (untimed.isEmpty) add],
                              ),
                              if (untimed.isNotEmpty) ...[
                                const SectionLabel('시간 없이'),
                                TileWrap(
                                  perRow: 4,
                                  slot: grid.small,
                                  children: [for (final e in untimed) tile(e), add],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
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

class _Entry {
  const _Entry.task(StudyTask this.task) : event = null;
  const _Entry.event(CalendarEvent this.event) : task = null;
  final StudyTask? task;
  final CalendarEvent? event;
  DateTime? get time => task?.start ?? event?.start;
}

/// 고른 날 요약: 할 일 완료 수, 일정 수, 그날 공부 목표 링.
class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.size,
    required this.name,
    required this.date,
    required this.done,
    required this.total,
    required this.events,
    required this.progress,
    required this.accent,
  });
  final double size;
  final String name;
  final DateTime date;
  final int done;
  final int total;
  final int events;
  final double progress;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final ring = (size * 0.36).clamp(44.0, 64.0);
    final pct = (progress * 100).round();
    return SquareTile(
      size: size,
      color: AppColors.tile,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      semanticLabel: '${Fmt.dateLong(date)}, 할 일 $total개 중 $done개 완료, 캘린더 일정 $events개, 공부 목표 $pct%',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              // "오늘 토요일"처럼 가까운 날은 이름을 붙이고, 아니면 요일만(날짜는 아래에 크게 있어요).
              name.contains('월 ') ? Fmt.weekday(date) : '$name ${Fmt.weekday(date)}',
              style: AppType.text(13, weight: FontWeight.w700, color: AppColors.inkMuted),
            ),
            Text('${date.month}월 ${date.day}일', style: AppType.text(17, weight: FontWeight.w800), maxLines: 1),
            const Spacer(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Count(label: '할 일', value: '$done/$total'),
                      const SizedBox(height: 4),
                      _Count(label: '일정', value: '$events'),
                    ],
                  ),
                ),
                ProgressRing(
                  size: ring,
                  value: progress,
                  color: accent,
                  trackColor: AppColors.background,
                  strokeWidth: 6,
                  child: Swap(
                    value: pct,
                    child: Text('$pct', style: AppType.number(13)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: AppType.text(12, color: AppColors.inkMuted)),
          const SizedBox(width: 6),
          Swap(
            value: value,
            child: Text(value, style: AppType.number(15)),
          ),
        ],
      ),
    );
  }
}

/// 휴대폰 캘린더 연결 상태(검은 바탕). 바뀐 일정이 있으면 그 수를 보여 주고, 누르면 고르는 화면을 열어요.
class _CalendarLinkTile extends StatelessWidget {
  const _CalendarLinkTile({
    required this.size,
    required this.access,
    required this.weekEvents,
    required this.changeCount,
    required this.onTap,
  });
  final double size;
  final CalendarAccess? access;
  final int weekEvents;
  final int changeCount;
  final VoidCallback onTap;

  (String, IconData) get _status {
    if (changeCount > 0) return ('일정 변경 $changeCount', Icons.update_rounded);
    return switch (access) {
      CalendarAccess.granted => ('일정 $weekEvents개 읽음', Icons.check_circle_rounded),
      CalendarAccess.notAsked => ('일정 불러오기', Icons.add_link_rounded),
      CalendarAccess.denied => ('권한 켜기', Icons.settings_outlined),
      null => ('확인하는 중', Icons.more_horiz_rounded),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (status, icon) = _status;
    final alert = changeCount > 0;
    return SquareTile(
      size: size,
      color: alert ? AppColors.alert : AppColors.strong,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: alert ? '캘린더 일정 변경 $changeCount개 확인하기' : '휴대폰 캘린더, $status',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.calendar_month_rounded, size: 22, color: AppColors.onStrong),
            const Spacer(),
            Text(
              '휴대폰 캘린더',
              style: AppType.text(17, weight: FontWeight.w800, color: AppColors.onStrong),
              maxLines: 2,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(icon, size: 16, color: alert ? AppColors.onStrong : AppColors.onStrongMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    status,
                    style: AppType.text(
                      13,
                      weight: FontWeight.w700,
                      color: alert ? AppColors.onStrong : AppColors.onStrongMuted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 일정이나 할 일 하나: 위에 시각, 아래에 이름. 할 일은 과목 색, 캘린더 일정은 회색이에요.
class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.size,
    required this.entry,
    required this.day,
    required this.subject,
    this.onTap,
    this.onLongPress,
  });
  final double size;
  final _Entry entry;
  final DateTime day;
  final Subject? subject;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = entry.task;
    final e = entry.event;
    final done = t?.done ?? false;
    final main = subject?.palette.main ?? AppColors.ink;
    final String when;
    if (e != null) {
      when = Fmt.span(e.start, e.end, allDay: e.allDay, day: day);
    } else if (t!.start != null) {
      when = Fmt.time(t.start!);
    } else {
      when = subject?.name ?? '할 일';
    }
    final title = t?.title ?? e!.title;
    // 화면의 "~18시", "23시~"는 읽어 줄 때 "18시까지", "23시부터"로.
    final heard = when.startsWith('~')
        ? '${when.substring(1)}까지'
        : when.endsWith('~')
        ? '${when.substring(0, when.length - 1)}부터'
        : when;
    final spoken = e != null
        ? '캘린더 일정 ${e.title}, $heard'
        : '${subject?.name ?? ''} 할 일 ${t!.title}, ${t.start == null ? '시간 없음' : when}${done ? ', 완료' : ''}';
    return SquareTile(
      size: size,
      color: e != null ? AppColors.tile : (done ? AppColors.background : subject?.palette.tint ?? AppColors.tile),
      borderColor: done ? AppColors.tile : null,
      radius: AppRadius.smallTile,
      padding: 8,
      onTap: onTap,
      onLongPress: onLongPress,
      semanticLabel: spoken,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 시각 줄 높이를 정해 둬서, 긴 시각("10–11시")이 줄어도 아래 제목 크기는 타일마다 같아요.
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(13) * 1.25,
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        when,
                        style: t != null && t.start == null
                            ? AppType.text(12, weight: FontWeight.w700, color: main)
                            : AppType.number(13, color: e != null ? AppColors.inkMuted : main),
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),
                  if (e != null)
                    const Icon(Icons.calendar_today_outlined, size: 13, color: AppColors.inkFaint)
                  else if (done)
                    const Icon(Icons.check_circle_rounded, size: 15, color: AppColors.inkFaint)
                  else if (t?.link != null)
                    Icon(Icons.link_rounded, size: 15, color: main),
                ],
              ),
            ),
            const SizedBox(height: 4),
            // 두 줄까지 보여 줘요. 큰 글씨에서 두 줄이 안 들어가면 줄 중간이 잘리지 않게 통째로 조금 줄여요.
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => ScaleDownBox(
                  width: box.maxWidth,
                  alignment: Alignment.topLeft,
                  child: Text(
                    title,
                    style: AppType.text(
                      12,
                      weight: FontWeight.w700,
                      color: done ? AppColors.inkFaint : AppColors.ink,
                    ).copyWith(height: 1.3, decoration: done ? TextDecoration.lineThrough : null),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
