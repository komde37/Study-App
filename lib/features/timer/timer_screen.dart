import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/progress_ring.dart';
import '../../design/widgets/screen_parts.dart';
import '../../design/widgets/square_tile.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../home/widgets/big_tiles.dart';
import '../home/widgets/small_tiles.dart';
import 'session_log_sheet.dart';

/// 타이머 탭: 재는 중이면 큰 시계, 아니면 지금 할 일이나 과목을 골라 시작해요.
class TimerScreen extends StatelessWidget {
  const TimerScreen({super.key, required this.controller, this.tabBar});

  final HomeController controller;
  final Widget? tabBar;

  @override
  Widget build(BuildContext context) {
    // 화면 폭에서 바로 구해요(페이지를 LayoutBuilder로 감싸면 움직이는 위젯 때문에 매 프레임 다시 배치돼요).
    final grid = TileGrid.of(context);
    final c = controller;
    final data = c.data;
    final today = data.today;
    final todayTasks = data.tasksOn(today);
    final nowTask = data.nowTask(todayTasks);
    final running = data.running;
    final studied = data.focusedMinutes;
    final goal = data.todayGoal;
    final todaySessions = todaySessionsOf(c);

    return Scaffold(
      backgroundColor: AppColors.background,
      // 탭 바를 직접 그릴 때(시안 비교)만 본문을 그 뒤까지 펼쳐요. 앱에서는 탭 껍데기(MainShell)가 맡아요.
      extendBody: tabBar != null,
      bottomNavigationBar: tabBar,
      body: CollapsingTitle(
        title: '타이머',
        child: SafeArea(
          bottom: false,
          child: Builder(
            builder: (context) {
              final full = grid.big * 2 + AppSpace.gap;
              return SingleChildScrollView(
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
                      '타이머',
                      trailing: Semantics(
                        label: goal > 0
                            ? '오늘 ${Fmt.duration(studied.toDouble())} 집중, 목표 ${Fmt.duration(goal.toDouble())}'
                            : '오늘 ${Fmt.duration(studied.toDouble())} 집중',
                        excludeSemantics: true,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '오늘 ',
                                style: AppType.text(13, color: AppColors.inkMuted),
                              ),
                              TextSpan(text: Fmt.hoursMinutes(studied.toDouble()), style: AppType.number(15)),
                              if (goal > 0)
                                TextSpan(
                                  text: ' / ${Fmt.hoursMinutes(goal.toDouble())}',
                                  style: AppType.number(13, weight: FontWeight.w500, color: AppColors.inkMuted),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.section),
                    // 재기 시작하면 위 칸이 화면 폭 시계로 커지고, 멈추면 다시 두 칸으로 접혀요.
                    SmoothSize(
                      alignment: Alignment.topCenter,
                      child: AnimatedSwitcher(
                        duration: Motion.of(context, Motion.medium),
                        switchInCurve: Motion.emphasized,
                        switchOutCurve: Curves.easeIn,
                        // 사라지는 쪽은 크기에 끼지 않아서, 높이가 바로 새 쪽으로 움직여요.
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.topCenter,
                          children: [
                            for (final p in previous) Positioned(top: 0, left: 0, right: 0, child: p),
                            ?current,
                          ],
                        ),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: child),
                        ),
                        child: running != null
                            ? _RunningHero(
                                key: const ValueKey('running'),
                                size: full,
                                session: running,
                                subject: data.subjectOrNull(running.subjectId),
                                task: todayTasks.where((t) => t.id == running.taskId).firstOrNull,
                                subjectProgress: switch (data.subjectOrNull(running.subjectId)) {
                                  final s? when data.todayGoalOf(s) > 0 => data.progressOf(s.id),
                                  _ => null,
                                },
                                clock: c.clock,
                                onStop: c.stopTimer,
                                onDone: running.taskId == null
                                    ? null
                                    : () async {
                                        await c.stopTimer();
                                        await c.setTaskDone(running.taskId!, true);
                                      },
                              )
                            : TileRow(
                                key: const ValueKey('idle'),
                                children: [
                                  NowTile(
                                    size: grid.big,
                                    task: nowTask,
                                    subject: nowTask == null ? null : data.subjectOrNull(nowTask.subjectId),
                                    isFocusTime: data.nowIsFocusTime,
                                    onTap: nowTask == null
                                        ? null
                                        : () => c.startTimer(subjectId: nowTask.subjectId, taskId: nowTask.id),
                                    emptyText: '할 일이나 분류를\n골라 시작해요',
                                  ),
                                  _TodayTile(size: grid.big, studied: studied, goal: goal, accent: data.accent.color),
                                ],
                              ),
                      ),
                    ),
                    SectionLabel(running == null ? '분류 골라 시작하기' : '분류'),
                    TileWrap(
                      perRow: 4,
                      slot: grid.small,
                      children: [
                        for (final s in data.subjects)
                          SubjectTile(
                            size: grid.small,
                            subject: s,
                            progress: data.todayGoalOf(s) > 0 ? data.progressOf(s.id) : null,
                            minutes: data.studiedMinutes[s.id] ?? 0,
                            selected: running?.subjectId == s.id,
                            actionLabel: running?.subjectId == s.id ? '타이머 멈추기' : '타이머 시작',
                            onTap: () => running?.subjectId == s.id ? c.stopTimer() : c.startTimer(subjectId: s.id),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.section + 4),
                    TileRow(
                      children: [
                        FocusTile(
                          size: grid.big,
                          focus: data.focus,
                          minutesByHour: data.focusMinutesByHour,
                          nowHour: data.now.hour,
                          accent: data.accent.color,
                        ),
                        _LogTile(
                          size: grid.big,
                          sessions: todaySessions,
                          subjectOf: data.subjectOrNull,
                          now: data.now,
                          onTap: todaySessions.isEmpty ? null : () => showSessionLogSheet(context, c),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 재는 중: 화면 폭 정사각형 타일 하나에 과목 색 링과 큰 시계.
class _RunningHero extends StatefulWidget {
  const _RunningHero({
    super.key,
    required this.size,
    required this.session,
    required this.subject,
    required this.task,
    this.subjectProgress,
    required this.clock,
    required this.onStop,
    this.onDone,
  });

  final double size;
  final StudySession session;
  final Subject? subject;
  final StudyTask? task;

  /// 분류의 오늘 목표 진행률. 분류가 없거나 목표를 정하지 않았으면 null(링은 비워 두고 목표 이야기를 하지 않아요).
  final double? subjectProgress;
  final DateTime Function() clock;
  final VoidCallback onStop;

  /// 멈추고 할 일을 완료로 체크해요. 할 일 없이 과목만 재면 null.
  final VoidCallback? onDone;

  @override
  State<_RunningHero> createState() => _RunningHeroState();
}

class _RunningHeroState extends State<_RunningHero> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.subject;
    final main = s?.palette.main ?? AppColors.strong;
    final text = Fmt.elapsed(widget.clock().difference(widget.session.start));
    final ring = widget.size * 0.56;
    return SizedBox.square(
      dimension: widget.size,
      child: Material(
        color: AppColors.strong,
        borderRadius: BorderRadius.circular(AppRadius.bigTile),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.bigTilePadding + 4),
          child: Column(
            children: [
              Row(
                children: [
                  // 과목 이름이 길어도(최대 20자) 줄 폭의 절반까지만 쓰고 말줄임해요.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: widget.size * 0.45),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        // 모노 과목은 검은 타일 위에서 안 보여서 한 단계 밝은 회색을 써요.
                        color: main == AppColors.strong ? AppColors.trackOnStrong : main,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        s?.name ?? '집중',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.text(13, weight: FontWeight.w700, color: AppColors.onStrong),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.task?.title ?? (s == null ? '집중' : '${s.name} 집중'),
                      style: AppType.text(15, weight: FontWeight.w700, color: AppColors.onStrong),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Semantics(
                label: switch (widget.subjectProgress) {
                  final p? => '${s?.name ?? '집중'} 타이머 $text, 오늘 분류 목표 ${(p * 100).round()}%',
                  null => '${s?.name ?? '집중'} 타이머 $text',
                },
                excludeSemantics: true,
                child: ProgressRing(
                  size: ring,
                  value: widget.subjectProgress ?? 0,
                  color: s == null ? AppColors.onStrong : s.palette.tint,
                  trackColor: AppColors.trackOnStrong,
                  strokeWidth: 10,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        // 1초마다 바뀐 자리만 굴러가요(10초·1분 자리가 넘어갈 때 함께).
                        child: RepaintBoundary(
                          child: RollingText(text, style: AppType.number(40, color: AppColors.onStrong)),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Pulse(color: s == null ? AppColors.onStrong : s.palette.tint, size: 7),
                          const SizedBox(width: 6),
                          Text(
                            '집중 중',
                            style: AppType.text(13, weight: FontWeight.w700, color: AppColors.onStrongMuted),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: _HeroButton(icon: Icons.stop_rounded, label: '멈추기', primary: true, onTap: widget.onStop),
                  ),
                  if (widget.onDone != null) ...[
                    const SizedBox(width: AppSpace.gap),
                    Expanded(
                      child: _HeroButton(icon: Icons.check_rounded, label: '다 했어요', onTap: widget.onDone!),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroButton extends StatelessWidget {
  const _HeroButton({required this.icon, required this.label, required this.onTap, this.primary = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? AppColors.strong : AppColors.onStrong;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
      onTap: onTap,
      child: Pressable(
        child: Material(
          color: primary ? AppColors.onStrong : AppColors.trackOnStrong,
          borderRadius: BorderRadius.circular(AppRadius.smallTile),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.smallTile),
            onTap: onTap,
            child: SizedBox(
              height: 52,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: fg),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: AppType.text(15, weight: FontWeight.w800, color: fg),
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

/// 오늘 집중한 시간. 하루 목표를 정했으면 목표 대비 링, 아니면 시간만.
class _TodayTile extends StatelessWidget {
  const _TodayTile({required this.size, required this.studied, required this.goal, required this.accent});
  final double size;
  final int studied;
  final int goal;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final p = goal <= 0 ? 0.0 : (studied / goal).clamp(0.0, 1.0);
    return SquareTile(
      size: size,
      color: AppColors.tile,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      semanticLabel: goal > 0
          ? '오늘 집중 ${Fmt.duration(studied.toDouble())}, 목표의 ${(p * 100).round()}%'
          : '오늘 집중 ${Fmt.duration(studied.toDouble())}, 목표 없음',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('오늘 집중', style: AppType.text(13, weight: FontWeight.w700)),
            const Spacer(),
            Center(
              child: ProgressRing(
                size: size * 0.5,
                value: p,
                color: accent,
                trackColor: AppColors.track,
                strokeWidth: 8,
                child: goal > 0
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CountUp(value: (p * 100).round(), style: AppType.number(17)),
                          Text('%', style: AppType.number(17)),
                        ],
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(Fmt.hoursMinutes(studied.toDouble()), style: AppType.number(17)),
                      ),
              ),
            ),
            const Spacer(),
            Text(
              goal > 0 ? '${Fmt.hoursMinutes(studied.toDouble())} / ${Fmt.hoursMinutes(goal.toDouble())}' : '목표 없음',
              style: AppType.number(13, weight: FontWeight.w500, color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// 오늘 잰 기록(최근 것부터).
class _LogTile extends StatelessWidget {
  const _LogTile({required this.size, required this.sessions, required this.subjectOf, required this.now, this.onTap});
  final double size;
  final List<StudySession> sessions;
  final Subject? Function(String? id) subjectOf;
  final DateTime now;

  /// 누르면 오늘 기록 전체를 보고 지울 수 있어요.
  final VoidCallback? onTap;

  static const _rowHeight = 24.0;

  @override
  Widget build(BuildContext context) {
    return SquareTile(
      size: size,
      color: AppColors.tile,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: onTap == null ? null : '오늘 기록 ${sessions.length}개, 보고 고치기',
      child: LayoutBuilder(
        builder: (context, box) {
          // 제목 줄은 20, 큰 글씨면 글 높이만큼(잘리지 않게). 남은 칸에 들어가는 만큼만 줄을 보여요.
          final header = math.max(20.0, MediaQuery.textScalerOf(context).scale(13) * 1.25);
          final fit = ((box.maxHeight - header - 6) / _rowHeight).floor().clamp(0, 6);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: header,
                child: Row(
                  children: [
                    Text('오늘 기록', style: AppType.text(13, weight: FontWeight.w700)),
                    const Spacer(),
                    if (onTap != null) const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.inkMuted),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              if (sessions.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      '아직 잰 기록이\n없어요',
                      textAlign: TextAlign.center,
                      style: AppType.text(13, color: AppColors.inkMuted),
                    ),
                  ),
                ),
              for (final s in sessions.take(fit))
                SizedBox(
                  height: _rowHeight,
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: subjectOf(s.subjectId)?.palette.main ?? AppColors.inkFaint,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.subjectId == null ? '분류 없음' : (subjectOf(s.subjectId)?.name ?? '지운 분류'),
                          style: AppType.text(13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        Fmt.hoursMinutes(s.minutesWithin(s.start, s.end ?? now, now)),
                        style: AppType.number(13, weight: FontWeight.w500, color: AppColors.inkMuted),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
