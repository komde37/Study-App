import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../design/progress_ring.dart';
import '../../design/tokens.dart';
import '../../domain/baseline.dart';
import '../../domain/condition_score.dart';
import '../../domain/dates.dart';
import '../../domain/focus_window.dart';
import '../../domain/models.dart';
import '../../domain/now_task.dart';
import '../../data/health_controller.dart';
import '../../data/planner_controller.dart';
import 'add_task_sheet.dart';
import 'sample_data.dart';

/// 하단 탭 번호. 타일을 누르면 해당 탭으로 이동해요.
abstract final class AppTab {
  static const home = 0;
  static const calendar = 1;
  static const timer = 2;
  static const health = 3;
  static const goal = 4;
}

/// 홈(타일 시안). 큰 타일 4개 + 제어센터식 건강 모듈.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.health,
    required this.onOpenTab,
    required this.onStartTask,
  });

  final PlannerController controller;
  final HealthController health;
  final ValueChanged<int> onOpenTab;

  /// "지금 할 일" 타일을 누르면 그 할 일로 타이머를 열어요.
  final ValueChanged<StudyTask> onStartTask;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  /// 건강앱을 연결하기 전에 쓰는 예시 값.
  final sample = HealthSample();

  /// 첫 화면 진입 때 타일이 순서대로 떠오르는 애니메이션.
  late final AnimationController entrance = AnimationController(
    vsync: this,
    duration: Motion.entrance,
  );
  bool entranceStarted = false;

  @override
  void dispose() {
    entrance.dispose();
    super.dispose();
  }

  /// 이번에 체크한 할 일은 목록에서 바로 사라지지 않고 줄을 그은 채 남아요.
  final Set<String> checkedThisSession = {};
  late int selectedDay = widget.controller.now.weekday - 1;

  Color get accent => AppColors.accentBlue;

  Future<void> toggleTask(String id) async {
    HapticFeedback.lightImpact();
    checkedThisSession.add(id);
    await widget.controller.toggleTask(id);
  }

  Future<void> addTask() => showAddTaskSheet(context, widget.controller);

  Future<void> deleteTask(StudyTask task) async {
    // 길게 누르면 iOS 액션 시트가 올라오고, 뒤 화면은 살짝 물러나요.
    HapticFeedback.mediumImpact();
    final choice = await showIosActionSheet(
      context,
      title: task.title,
      actions: const [('삭제', true)],
    );
    if (choice == 0) {
      HapticFeedback.lightImpact();
      await widget.controller.deleteTask(task.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, widget.health]),
      builder: (context, _) {
        if (!widget.controller.loaded) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!entranceStarted) {
          entranceStarted = true;
          entrance.duration = Motion.of(context, Motion.entrance);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) entrance.forward();
          });
        }
        return _buildHome(context);
      },
    );
  }

  Widget _buildHome(BuildContext context) {
    final c = widget.controller;
    final now = c.now;
    final nowMinute = now.hour * 60 + now.minute;
    final tasks = c.todayTasks;
    final events = c.hasSampleData
        ? sample.sampleEvents
        : const <CalendarEvent>[];
    final h = widget.health;
    final live = h.isLive;
    final healthToday = live ? h.data!.today : sample.today;
    final healthHistory = live ? h.data!.history : sample.history;
    final healthSubtitle = !live
        ? '예시 데이터'
        : healthHistory.length < minDaysForBaseline
        ? '기준 만드는 중'
        : '${hhmm(h.syncedAt!.hour * 60 + h.syncedAt!.minute)} 동기화';
    final focus = c.focusWindow;
    final styles = c.subjectById;
    final week = c.thisWeekProgress;
    final condition = computeCondition(
      today: healthToday,
      history: healthHistory,
    );
    // 기준이 아직 없으면(7일 미만) 오늘 값을 기준선으로 두어 화살표가 "비슷"으로 보여요.
    final baseline =
        HealthBaseline.fromHistory(healthHistory) ??
        HealthBaseline(
          sleepMinutes: healthToday.sleepMinutes.toDouble(),
          exerciseMinutes: healthToday.exerciseMinutes.toDouble(),
          steps: healthToday.steps.toDouble(),
          hrv: healthToday.hrv,
          days: 0,
        );
    final pick = pickNowTask(
      tasks: tasks,
      events: events,
      nowMinute: nowMinute,
      focus: focus,
      subjectProgress: c.subjectProgressToday,
    );

    return CollapsingTitle(
      title:
          '${koreanDateLabel(now)} · ${ddayLabel(daysUntil(now, c.examDate))}',
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final inner = constraints.maxWidth - AppSpace.side * 2;
            final big = (inner - AppSpace.gap) / 2;
            final unit = (inner - AppSpace.gap * 3) / 4;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpace.side,
                12,
                AppSpace.side,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StaggerIn(
                    animation: entrance,
                    index: 0,
                    child: _Header(
                      dateLabel: koreanDateLabel(now),
                      dday: ddayLabel(daysUntil(now, c.examDate)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  StaggerIn(
                    animation: entrance,
                    index: 1,
                    child: _WeekStrip(
                      monday: mondayOf(now),
                      todayIndex: now.weekday - 1,
                      selectedIndex: selectedDay,
                      pastProgress: week,
                      todayProgress: week[now.weekday - 1],
                      accent: accent,
                      onSelect: (i) {
                        HapticFeedback.selectionClick();
                        setState(() => selectedDay = i);
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      StaggerIn(
                        animation: entrance,
                        index: 2,
                        child: _ConditionTile(
                          size: big,
                          condition: condition,
                          accent: accent,
                          onTap: () => widget.onOpenTab(AppTab.health),
                        ),
                      ),
                      const SizedBox(width: AppSpace.gap),
                      StaggerIn(
                        animation: entrance,
                        index: 3,
                        child: _NowTile(
                          size: big,
                          pick: pick,
                          subjects: styles,
                          onOpenTimer: () => widget.onOpenTab(AppTab.timer),
                          onStart: widget.onStartTask,
                          onDone: (task) => toggleTask(task.id),
                          onPostpone: (task) =>
                              widget.controller.postponeTask(task.id),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.gap),
                  Row(
                    children: [
                      StaggerIn(
                        animation: entrance,
                        index: 4,
                        child: _TodayListTile(
                          size: big,
                          tasks: tasks,
                          events: events,
                          subjects: styles,
                          checkedThisSession: checkedThisSession,
                          nowTaskId: pick?.task.id,
                          onToggle: toggleTask,
                          onDelete: deleteTask,
                          onAdd: addTask,
                        ),
                      ),
                      const SizedBox(width: AppSpace.gap),
                      StaggerIn(
                        animation: entrance,
                        index: 5,
                        child: _FocusTile(
                          size: big,
                          focus: focus,
                          byHour: c.focusByHour,
                          nowHour: now.hour,
                          accent: accent,
                          onTap: () => widget.onOpenTab(AppTab.timer),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _HealthControlCenter(
                    unit: unit,
                    today: healthToday,
                    baseline: baseline,
                    sourceLabel: healthSubtitle,
                    entrance: entrance,
                    onTap: () => widget.onOpenTab(AppTab.health),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// ── 상단: 날짜와 D-day ─────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.dateLabel, required this.dday});

  final String dateLabel;
  final String dday;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Semantics(
            header: true,
            child: Text(
              dateLabel,
              style: AppText.body(
                size: 19,
                weight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: const BoxDecoration(
              color: AppColors.strong,
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
            child: Swap(
              value: dday,
              child: Text(
                dday,
                style: AppText.number(size: 13, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── 주간 날짜 링 ──────────────────────────────────────────────────

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.monday,
    required this.todayIndex,
    required this.selectedIndex,
    required this.pastProgress,
    required this.todayProgress,
    required this.accent,
    required this.onSelect,
  });

  final DateTime monday;
  final int todayIndex;
  final int selectedIndex;
  final List<double> pastProgress;
  final double todayProgress;
  final Color accent;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [for (var i = 0; i < 7; i++) Expanded(child: _dayButton(i))],
    );
  }

  Widget _dayButton(int i) {
    final day = DateTime(monday.year, monday.month, monday.day + i);
    final pct = i < todayIndex
        ? pastProgress[i]
        : (i == todayIndex ? todayProgress : 0.0);
    final selected = i == selectedIndex;
    final numberColor = selected
        ? Colors.white
        : (i == 6 ? AppColors.sunday : AppColors.text);
    return Semantics(
      button: true,
      selected: selected,
      label: '${day.month}월 ${day.day}일, 달성 ${(pct * 100).round()}%',
      excludeSemantics: true,
      child: Pressable(
        scale: 0.9,
        child: InkResponse(
          onTap: () => onSelect(i),
          radius: 24,
          child: SizedBox(
            height: 44,
            child: Center(
              child: ProgressRing(
                size: 40,
                strokeWidth: 3,
                progress: pct,
                color: selected ? accent : AppColors.strong,
                fillColor: selected ? AppColors.strong : Colors.white,
                duration: Duration(milliseconds: 700 + i * 60),
                child: AnimatedDefaultTextStyle(
                  style: AppText.number(size: 14, color: numberColor),
                  duration: Motion.medium,
                  curve: Motion.standard,
                  child: Text('${day.day}'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── 큰 타일 공통 ──────────────────────────────────────────────────

class _BigTile extends StatelessWidget {
  const _BigTile({
    required this.size,
    required this.color,
    required this.child,
    this.onTap,
    this.semanticsLabel,
  });

  final double size;
  final Color color;
  final Widget child;
  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final body = Padding(padding: const EdgeInsets.all(14), child: child);
    final tile = SizedBox.square(
      dimension: size,
      child: Semantics(
        button: onTap != null,
        label: semanticsLabel,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: color),
          duration: Motion.of(context, Motion.medium),
          curve: Motion.standard,
          builder: (context, c, child) => Material(
            color: c,
            // iOS처럼 연속 곡률(슈퍼타원) 모서리.
            shape: const RoundedSuperellipseBorder(
              borderRadius: BorderRadius.all(Radius.circular(AppRadius.big)),
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
          child: onTap == null ? body : InkWell(onTap: onTap, child: body),
        ),
      ),
    );
    return onTap == null ? tile : Pressable(child: tile);
  }
}

// ── 컨디션 ───────────────────────────────────────────────────────

class _ConditionTile extends StatelessWidget {
  const _ConditionTile({
    required this.size,
    required this.condition,
    required this.accent,
    required this.onTap,
  });

  final double size;
  final Condition condition;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ringSize = (size * 0.48).clamp(56.0, 84.0);
    final (
      double progress,
      String center,
      String headline,
    ) = switch (condition) {
      ConditionScore(:final score, :final headline) => (
        score / 100,
        '$score',
        headline,
      ),
      ConditionBuilding(:final daysCollected, :final daysNeeded) => (
        daysCollected / daysNeeded,
        '$daysCollected/$daysNeeded',
        '기준 만드는 중',
      ),
    };
    return _BigTile(
      size: size,
      color: AppColors.strong,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(Icons.monitor_heart_outlined, size: 16, color: accent),
              const SizedBox(width: 6),
              Text(
                '컨디션',
                style: AppText.body(size: 13, color: AppColors.onStrongSub),
              ),
            ],
          ),
          Center(
            child: ProgressRing(
              size: ringSize,
              strokeWidth: 8,
              progress: progress,
              color: accent,
              trackColor: AppColors.darkRingTrack,
              child: condition is ConditionScore
                  ? CountUp(
                      value: (condition as ConditionScore).score,
                      style: AppText.number(size: 30, color: Colors.white),
                      duration: const Duration(milliseconds: 1100),
                    )
                  : Text(
                      center,
                      style: AppText.number(size: 20, color: Colors.white),
                    ),
            ),
          ),
          Swap(
            value: headline,
            alignment: Alignment.centerLeft,
            child: Text(
              headline,
              style: AppText.body(
                size: 14,
                weight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── 지금 할 일 ───────────────────────────────────────────────────

class _NowTile extends StatefulWidget {
  const _NowTile({
    required this.size,
    required this.pick,
    required this.subjects,
    required this.onOpenTimer,
    required this.onStart,
    required this.onDone,
    required this.onPostpone,
  });

  final double size;
  final NowPick? pick;
  final Map<String, SubjectStyle> subjects;
  final VoidCallback onOpenTimer;
  final ValueChanged<StudyTask> onStart;
  final ValueChanged<StudyTask> onDone;
  final ValueChanged<StudyTask> onPostpone;

  @override
  State<_NowTile> createState() => _NowTileState();
}

/// "지금 할 일": 오른쪽 아래 링 버튼 위로 숫자가 피어오르고(ZEN.COM),
/// 링을 누르면 시작·완료·미루기 세 버튼으로 쪼개져 펼쳐져요.
class _NowTileState extends State<_NowTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController split = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 730),
    reverseDuration: const Duration(milliseconds: 360),
  );

  bool get expanded =>
      split.status == AnimationStatus.forward ||
      split.status == AnimationStatus.completed;

  static const ring = 40.0;

  @override
  void didUpdateWidget(_NowTile old) {
    super.didUpdateWidget(old);
    if (old.pick?.task.id != widget.pick?.task.id) split.value = 0;
  }

  @override
  void dispose() {
    split.dispose();
    super.dispose();
  }

  void toggle() {
    HapticFeedback.mediumImpact();
    split.duration = Motion.of(context, const Duration(milliseconds: 730));
    split.reverseDuration = Motion.of(
      context,
      const Duration(milliseconds: 360),
    );
    expanded ? split.reverse() : split.forward();
  }

  void run(ValueChanged<StudyTask> action, StudyTask task) {
    HapticFeedback.lightImpact();
    split.reverse();
    action(task);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pick;
    final size = widget.size;
    if (p == null) {
      return _BigTile(
        size: size,
        color: AppColors.tile,
        onTap: widget.onOpenTimer,
        child: Center(
          child: Text(
            '남은 할 일이 없어요\n타이머 열기',
            textAlign: TextAlign.center,
            style: AppText.body(size: 14, weight: FontWeight.w700),
          ),
        ),
      );
    }
    final subject =
        widget.subjects[p.task.subjectId] ??
        SubjectStyle(
          id: p.task.subjectId,
          name: '과목',
          color: AppColors.strong,
          goalMinutes: 0,
        );
    return AnimatedBuilder(
      animation: split,
      builder: (context, _) {
        final t = split.value;
        return _BigTile(
          size: size,
          color: subject.color,
          // 펼친 상태에서 빈 곳을 누르면 접히고, 접힌 상태에서 누르면 타이머로 가요.
          onTap: expanded ? toggle : () => widget.onStart(p.task),
          semanticsLabel:
              '지금 할 일: ${subject.name} ${p.task.title}, ${hhmm(p.task.startMinute)} 시작',
          // 할 일이 바뀌면 내용이 옆으로 밀려나며 바뀌어요.
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.medium),
            switchInCurve: Motion.emphasized,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0.08, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey(p.task.id),
              child: _content(p, subject, t),
            ),
          ),
        );
      },
    );
  }

  Widget _content(NowPick p, SubjectStyle subject, double t) {
    final size = widget.size;
    final inner = size - 28;
    final fadeOut = (1 - t / 0.4).clamp(0.0, 1.0);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.all(Radius.circular(999)),
                  ),
                  child: Text(
                    '지금',
                    style: AppText.body(
                      size: 12,
                      weight: FontWeight.w700,
                      color: subject.color,
                    ),
                  ),
                ),
                if (p.byFocus)
                  const Tooltip(
                    message: '집중이 가장 잘 되는 시간',
                    child: Icon(Icons.bolt, size: 18, color: Colors.white),
                  ),
              ],
            ),
            Opacity(
              opacity: fadeOut,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subject.name,
                    style: AppText.body(
                      size: 13,
                      color: const Color(0xD9FFFFFF),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    keepAll(p.task.title),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body(
                      size: size >= 170 ? 22 : 18,
                      weight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.2,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: ring,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Opacity(
                    opacity: fadeOut,
                    child: Text(
                      hhmm(p.task.startMinute),
                      style: AppText.number(size: 16, color: Colors.white),
                    ),
                  ),
                  _Ring(t: t, onTap: toggle),
                ],
              ),
            ),
          ],
        ),
        if (t > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SplitActions(
              t: t,
              circle: 38,
              spacing: (inner - 38) / 2,
              fill: Colors.white,
              iconColor: subject.color,
              labelColor: Colors.white,
              // 링 버튼 자리(오른쪽 아래)에서 출발해요.
              origin: Offset(
                inner / 2 - ring / 2,
                (38 + 4 + 15) - 38 / 2 - ring / 2 - 1,
              ),
              actions: [
                (
                  Icons.play_arrow_rounded,
                  '시작',
                  () => run(widget.onStart, p.task),
                ),
                (Icons.check_rounded, '완료', () => run(widget.onDone, p.task)),
                (
                  Icons.update_rounded,
                  '미루기',
                  () => run(widget.onPostpone, p.task),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 흰 링 버튼. 쉬는 동안 위로 0·1이 피어오르고, 누르면 꽉 찬 원이 되며 쪼개질 준비를 해요.
class _Ring extends StatelessWidget {
  const _Ring({required this.t, required this.onTap});

  final double t;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const d = _NowTileState.ring;
    final fill = (t / 0.12).clamp(0.0, 1.0);
    return Semantics(
      button: true,
      label: '할 일 동작 펼치기',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: d + 8,
          height: d,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (t == 0)
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: d - 4,
                  height: 34,
                  child: FloatingDigits(color: Color(0xE6FFFFFF), fontSize: 11),
                ),
              Opacity(
                opacity: (1 - t / 0.18).clamp(0.0, 1.0),
                child: Container(
                  width: d,
                  height: d,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color.lerp(
                      const Color(0x00FFFFFF),
                      Colors.white,
                      fill,
                    ),
                    border: Border.all(color: Colors.white, width: 4),
                  ),
                  child: Icon(
                    Icons.more_horiz_rounded,
                    size: 20,
                    color: Color.lerp(
                      Colors.white,
                      const Color(0x00FFFFFF),
                      fill,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── 오늘 일정 ────────────────────────────────────────────────────

class _ListItem {
  const _ListItem.task(StudyTask this.task) : event = null;
  const _ListItem.event(CalendarEvent this.event) : task = null;

  final StudyTask? task;
  final CalendarEvent? event;

  int get start => task?.startMinute ?? event!.startMinute;
  String get key => task != null ? 'task-${task!.id}' : 'event-${event!.id}';
}

class _TodayListTile extends StatelessWidget {
  const _TodayListTile({
    required this.size,
    required this.tasks,
    required this.events,
    required this.subjects,
    required this.checkedThisSession,
    required this.nowTaskId,
    required this.onToggle,
    required this.onDelete,
    required this.onAdd,
  });

  final double size;
  final List<StudyTask> tasks;
  final List<CalendarEvent> events;
  final Map<String, SubjectStyle> subjects;
  final VoidCallback onAdd;
  final Set<String> checkedThisSession;
  final String? nowTaskId;
  final ValueChanged<String> onToggle;

  /// 길게 누르면 지우기.
  final ValueChanged<StudyTask> onDelete;

  @override
  Widget build(BuildContext context) {
    // 미완료 할 일과 일정을 시간순으로. 이번에 체크한 건 줄을 그은 채 남겨요.
    final items = <_ListItem>[
      for (final t in tasks)
        if (!t.done || checkedThisSession.contains(t.id)) _ListItem.task(t),
      for (final e in events) _ListItem.event(e),
    ]..sort((a, b) => a.start.compareTo(b.start));
    final maxRows = ((size - 28 - 32) / 28).floor().clamp(1, 4);
    final shown = items.take(maxRows).toList();
    final doneCount = tasks.where((t) => t.done).length;

    return _BigTile(
      size: size,
      color: AppColors.tile,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  '오늘 일정',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(size: 13, weight: FontWeight.w700),
                ),
              ),
              Row(
                children: [
                  Swap(
                    value: '$doneCount/${tasks.length}',
                    child: Text(
                      '$doneCount/${tasks.length}',
                      style: AppText.number(
                        size: 13,
                        weight: FontWeight.w500,
                        color: AppColors.subText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox.square(
                    dimension: 28,
                    child: IconButton(
                      onPressed: onAdd,
                      tooltip: '할 일 추가',
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.add, color: AppColors.text),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.medium),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: shown.isEmpty
                  ? Center(
                      key: const ValueKey('empty'),
                      child: Text(
                        '+를 눌러\n할 일을 추가해요',
                        textAlign: TextAlign.center,
                        style: AppText.body(
                          size: 13,
                          color: AppColors.subText,
                          height: 1.4,
                        ),
                      ),
                    )
                  : ClipRect(
                      key: const ValueKey('rows'),
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        maxHeight: double.infinity,
                        child: AnimatedKeyedColumn(
                          children: [
                            for (final item in shown)
                              KeyedSubtree(
                                key: ValueKey(item.key),
                                child: _row(item),
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(_ListItem item) {
    final event = item.event;
    if (event != null) {
      return SizedBox(
        height: 28,
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today_outlined,
              size: 15,
              color: AppColors.subText,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                event.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.body(size: 13, color: AppColors.subText),
              ),
            ),
          ],
        ),
      );
    }
    final t = item.task!;
    final color = subjects[t.subjectId]?.color ?? AppColors.strong;
    final style = t.done
        ? AppText.body(
            size: 13,
            color: AppColors.faint,
            decoration: TextDecoration.lineThrough,
          )
        : AppText.body(
            size: 13,
            weight: t.id == nowTaskId ? FontWeight.w700 : FontWeight.w400,
          );
    return Semantics(
      checked: t.done,
      label: t.title,
      excludeSemantics: true,
      onTap: () => onToggle(t.id),
      onLongPress: () => onDelete(t),
      onLongPressHint: '지우기',
      child: InkWell(
        onTap: () => onToggle(t.id),
        onLongPress: () => onDelete(t),
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 28,
          child: Row(
            children: [
              _CheckBox(done: t.done, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: AnimatedDefaultTextStyle(
                  style: style,
                  duration: Motion.medium,
                  curve: Motion.standard,
                  child: Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 체크하면 색이 차오르고 체크 표시가 튀어나와요.
class _CheckBox extends StatelessWidget {
  const _CheckBox({required this.done, required this.color});

  final bool done;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.of(context, Motion.short),
      curve: Motion.standard,
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: done ? color : Colors.white,
        border: Border.all(color: color, width: 1.6),
        borderRadius: BorderRadius.circular(done ? 5 : 4),
      ),
      child: AnimatedScale(
        scale: done ? 1 : 0,
        duration: Motion.of(context, Motion.medium),
        curve: done ? Motion.springy : Curves.easeIn,
        child: const Icon(Icons.check, size: 12, color: Colors.white),
      ),
    );
  }
}

// ── 집중 시간대 ──────────────────────────────────────────────────

class _FocusTile extends StatelessWidget {
  const _FocusTile({
    required this.size,
    required this.focus,
    required this.byHour,
    required this.nowHour,
    required this.accent,
    required this.onTap,
  });

  final double size;
  final FocusWindow? focus;
  final Map<int, int> byHour;
  final int nowHour;
  final Color accent;
  final VoidCallback onTap;

  /// 막대는 9시부터 20시까지 12칸.
  static const firstHour = 9;
  static const hours = 12;

  @override
  Widget build(BuildContext context) {
    final f = focus;
    final maxMinutes = byHour.values.fold<int>(1, (a, b) => b > a ? b : a);
    return _BigTile(
      size: size,
      color: AppColors.tile,
      onTap: onTap,
      semanticsLabel: f == null ? '집중 시간대: 기록 없음' : '집중 시간대 ${f.label}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '집중 시간대',
            style: AppText.body(size: 13, weight: FontWeight.w700),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Swap(
              value: f?.label ?? '기록 없음',
              alignment: Alignment.centerLeft,
              child: Text(
                f?.label ?? '기록 없음',
                style: AppText.number(size: 24, letterSpacing: -0.5),
              ),
            ),
          ),
          SizedBox(
            height: size >= 170 ? 56 : 48,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < hours; i++) ...[
                  if (i > 0) const SizedBox(width: 3),
                  Expanded(
                    child: _bar(context, i, firstHour + i, maxMinutes, f),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(
    BuildContext context,
    int index,
    int hour,
    int maxMinutes,
    FocusWindow? f,
  ) {
    final minutes = byHour[hour] ?? 0;
    final h = (minutes / maxMinutes * (size >= 170 ? 54 : 46)).clamp(4.0, 54.0);
    final Color color;
    if (hour == nowHour) {
      color = accent;
    } else if (f != null && f.containsHour(hour)) {
      color = AppColors.strong;
    } else {
      color = AppColors.line;
    }
    // 막대가 왼쪽부터 차례로 자라 올라와요.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: h),
      duration: Motion.of(context, Duration(milliseconds: 650 + index * 45)),
      curve: Motion.emphasized,
      builder: (context, v, _) => AnimatedContainer(
        duration: Motion.of(context, Motion.medium),
        height: v < 4 ? 4 : v,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

// ── 건강: 제어센터식 모듈 ─────────────────────────────────────────

/// 세로 슬라이더 2개(수면, 운동), 원형 2개(걸음, 회복), 알약형 1개(건강 앱).
class _HealthControlCenter extends StatelessWidget {
  const _HealthControlCenter({
    required this.unit,
    required this.today,
    required this.baseline,
    required this.sourceLabel,
    required this.entrance,
    required this.onTap,
  });

  final double unit;
  final DailyHealth today;
  final HealthBaseline baseline;
  final String sourceLabel;
  final Animation<double> entrance;
  final VoidCallback onTap;

  static const sleepScaleMinutes = 12 * 60;
  static const exerciseScaleMinutes = 60;

  @override
  Widget build(BuildContext context) {
    final sleepTrend = compareToBaseline(
      today.sleepMinutes,
      baseline.sleepMinutes,
    );
    final exerciseTrend = compareToBaseline(
      today.exerciseMinutes,
      baseline.exerciseMinutes,
    );
    final stepsTrend = compareToBaseline(today.steps, baseline.steps);
    final hrv = today.hrv;
    final baseHrv = baseline.hrv;
    final recoveryTrend = (hrv != null && baseHrv != null)
        ? compareToBaseline(hrv, baseHrv)
        : null;

    final sleepH = today.sleepMinutes ~/ 60;
    final sleepM = today.sleepMinutes % 60;

    return SizedBox(
      height: unit * 2 + AppSpace.gap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: unit,
            child: StaggerIn(
              animation: entrance,
              index: 6,
              child: _HealthSlider(
                name: '수면',
                value: '$sleepH:${sleepM.toString().padLeft(2, '0')}',
                ratio: today.sleepMinutes / sleepScaleMinutes,
                baseRatio: baseline.sleepMinutes / sleepScaleMinutes,
                icon: Icons.bedtime_outlined,
                tint: const Color(0xFFA5B4FC),
                semantics:
                    '어젯밤 수면 $sleepH시간 $sleepM분, ${_trendWords(sleepTrend, '많음', '적음')}',
                onTap: onTap,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.gap),
          SizedBox(
            width: unit,
            child: StaggerIn(
              animation: entrance,
              index: 7,
              child: _HealthSlider(
                name: '운동',
                value: '${today.exerciseMinutes}분',
                ratio: today.exerciseMinutes / exerciseScaleMinutes,
                baseRatio: baseline.exerciseMinutes / exerciseScaleMinutes,
                icon: Icons.local_fire_department_outlined,
                tint: const Color(0xFFFFB020),
                semantics:
                    '어제 운동 ${today.exerciseMinutes}분, ${_trendWords(exerciseTrend, '많음', '적음')}',
                onTap: onTap,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.gap),
          SizedBox(
            width: unit * 2 + AppSpace.gap,
            child: Column(
              children: [
                SizedBox(
                  height: unit,
                  child: Row(
                    children: [
                      StaggerIn(
                        animation: entrance,
                        index: 8,
                        child: _HealthCircle(
                          size: unit,
                          name: '걸음',
                          value: _compactSteps(today.steps),
                          icon: Icons.directions_walk,
                          trend: stepsTrend,
                          semantics:
                              '오늘 걸음 ${today.steps}, ${_trendWords(stepsTrend, '많음', '적음')}',
                          onTap: onTap,
                        ),
                      ),
                      const SizedBox(width: AppSpace.gap),
                      if (recoveryTrend != null)
                        StaggerIn(
                          animation: entrance,
                          index: 9,
                          child: _HealthCircle(
                            size: unit,
                            name: '회복',
                            value: switch (recoveryTrend) {
                              Trend.up => '좋음',
                              Trend.flat => '보통',
                              Trend.down => '낮음',
                            },
                            icon: Icons.favorite_border,
                            trend: recoveryTrend,
                            semantics:
                                '회복 상태 ${_trendWords(recoveryTrend, '좋음', '낮음')}',
                            onTap: onTap,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.gap),
                SizedBox(
                  height: unit,
                  child: StaggerIn(
                    animation: entrance,
                    index: 10,
                    child: _HealthPill(subtitle: sourceLabel, onTap: onTap),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _trendWords(Trend t, String more, String less) => switch (t) {
    Trend.up => '평소보다 $more',
    Trend.flat => '평소와 비슷',
    Trend.down => '평소보다 $less',
  };

  static String _compactSteps(int steps) =>
      steps >= 1000 ? '${(steps / 1000).toStringAsFixed(1)}k' : '$steps';
}

class _HealthSlider extends StatelessWidget {
  const _HealthSlider({
    required this.name,
    required this.value,
    required this.ratio,
    required this.baseRatio,
    required this.icon,
    required this.tint,
    required this.semantics,
    required this.onTap,
  });

  final String name;
  final String value;
  final double ratio;
  final double baseRatio;
  final IconData icon;
  final Color tint;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => TweenAnimationBuilder<double>(
        // 처음엔 바닥에서 차오르고, 값이 바뀌면 그 높이까지 부드럽게 움직여요.
        tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
        duration: Motion.of(context, const Duration(milliseconds: 1100)),
        curve: Motion.emphasized,
        builder: (context, animatedRatio, _) =>
            _slider(context, c, animatedRatio),
      ),
    );
  }

  Widget _slider(BuildContext context, BoxConstraints c, double animatedRatio) {
    {
      {
        final h = c.maxHeight;
        final w = c.maxWidth;
        final fill = h * animatedRatio;
        final base = h * baseRatio.clamp(0.0, 1.0);
        final topOnFill = fill > h - 64;
        final tickOnFill = base < fill;
        final iconOnFill = fill >= 64;
        return Semantics(
          button: true,
          label: semantics,
          excludeSemantics: true,
          child: Pressable(
            child: Material(
              color: AppColors.tile,
              borderRadius: BorderRadius.circular(w / 2),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: fill,
                      child: const ColoredBox(color: AppColors.strong),
                    ),
                    // 평소 기준선
                    Positioned(
                      left: 14,
                      right: 10,
                      bottom: base - 7,
                      height: 14,
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                color: tickOnFill
                                    ? const Color(0x99FFFFFF)
                                    : AppColors.faint,
                                borderRadius: BorderRadius.circular(1),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '평소',
                            style: AppText.body(
                              size: 12,
                              height: 1.1,
                              color: tickOnFill
                                  ? AppColors.onStrongSub
                                  : AppColors.subText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      top: 16,
                      left: 0,
                      right: 0,
                      child: Column(
                        children: [
                          Text(
                            value,
                            style: AppText.number(
                              size: 18,
                              height: 1.1,
                              color: topOnFill ? Colors.white : AppColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            name,
                            style: AppText.body(
                              size: 12,
                              color: topOnFill
                                  ? AppColors.onStrongSub
                                  : AppColors.subText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 18,
                      left: 0,
                      right: 0,
                      child: TweenAnimationBuilder<Color?>(
                        tween: ColorTween(
                          end: iconOnFill ? tint : AppColors.text,
                        ),
                        duration: Motion.of(context, Motion.short),
                        builder: (context, color, _) =>
                            Icon(icon, size: 24, color: color),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
    }
  }
}

class _HealthCircle extends StatelessWidget {
  const _HealthCircle({
    required this.size,
    required this.name,
    required this.value,
    required this.icon,
    required this.trend,
    required this.semantics,
    required this.onTap,
  });

  final double size;
  final String name;
  final String value;
  final IconData icon;
  final Trend trend;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 평소보다 좋으면 제어센터의 켜진 버튼처럼 파랗게 채워요.
    final good = trend == Trend.up;
    final fg = good ? Colors.white : AppColors.text;
    final arrow = switch (trend) {
      Trend.up => Icons.arrow_upward_rounded,
      Trend.flat => Icons.remove_rounded,
      Trend.down => Icons.arrow_downward_rounded,
    };
    return SizedBox.square(
      dimension: size,
      child: Semantics(
        button: true,
        label: semantics,
        excludeSemantics: true,
        child: Pressable(
          scale: 0.92,
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(
              begin: AppColors.tile,
              end: good ? AppColors.good : AppColors.tile,
            ),
            duration: Motion.of(context, const Duration(milliseconds: 900)),
            curve: Motion.emphasized,
            builder: (context, bg, child) => Material(
              color: bg,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: child,
            ),
            child: InkWell(
              onTap: onTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: fg),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          value,
                          style: AppText.number(
                            size: 15,
                            height: 1.2,
                            color: fg,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(arrow, size: 13, color: fg),
                      ],
                    ),
                  ),
                  Text(
                    name,
                    style: AppText.body(
                      size: 12,
                      height: 1.2,
                      color: good ? AppColors.onGoodSub : AppColors.subText,
                    ),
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

class _HealthPill extends StatelessWidget {
  const _HealthPill({required this.subtitle, required this.onTap});

  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '건강 앱: $subtitle',
      excludeSemantics: true,
      child: Pressable(
        child: Material(
          color: AppColors.tile,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.sync,
                      size: 22,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '건강 앱',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body(
                            size: 14,
                            weight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                        Swap(
                          value: subtitle,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body(
                              size: 12,
                              height: 1.3,
                              color: AppColors.subText,
                            ),
                          ),
                        ),
                      ],
                    ),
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
