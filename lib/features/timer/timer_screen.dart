import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/planner_controller.dart';
import '../../design/motion.dart';
import '../../design/progress_ring.dart';
import '../../design/tokens.dart';
import '../../domain/models.dart';

String minutesLabel(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m분';
  if (m == 0) return '$h시간';
  return '$h시간 $m분';
}

/// 집중 타이머. 끝내면 기록이 기기 DB에 저장되고 주간 링·집중 시간대에 반영돼요.
class TimerScreen extends StatefulWidget {
  const TimerScreen({
    super.key,
    required this.controller,
    required this.launch,
  });

  final PlannerController controller;

  /// 홈의 "지금 할 일"에서 넘어온 할 일.
  final ValueNotifier<StudyTask?> launch;

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  String? subjectId;
  String? taskId;
  DateTime? startedAt;
  final stopwatch = Stopwatch();
  Timer? ticker;

  bool get running => stopwatch.isRunning;
  bool get idle => !running && stopwatch.elapsed == Duration.zero;

  @override
  void initState() {
    super.initState();
    widget.launch.addListener(_onLaunch);
    _onLaunch();
  }

  @override
  void dispose() {
    ticker?.cancel();
    widget.launch.removeListener(_onLaunch);
    super.dispose();
  }

  void _onLaunch() {
    final t = widget.launch.value;
    if (t == null || !idle) return;
    setState(() {
      subjectId = t.subjectId;
      taskId = t.id;
    });
  }

  void start() {
    if (subjectId == null) return;
    HapticFeedback.mediumImpact();
    startedAt ??= widget.controller.now;
    stopwatch.start();
    ticker?.cancel();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    setState(() {});
  }

  void pause() {
    HapticFeedback.lightImpact();
    stopwatch.stop();
    ticker?.cancel();
    setState(() {});
  }

  Future<void> finish() async {
    HapticFeedback.mediumImpact();
    stopwatch.stop();
    ticker?.cancel();
    final minutes = stopwatch.elapsed.inMinutes;
    final saved = await widget.controller.addFocusSession(
      subjectId: subjectId!,
      taskId: taskId,
      start: startedAt ?? widget.controller.now,
      minutes: minutes,
    );
    stopwatch.reset();
    startedAt = null;
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved ? '${minutesLabel(minutes)} 기록했어요' : '1분보다 짧아서 저장하지 않았어요',
        ),
      ),
    );
  }

  String _clock(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        if (!c.loaded) return const Center(child: CircularProgressIndicator());
        final subject = c.subjectById[subjectId];
        final elapsedMinutes = stopwatch.elapsed.inMinutes;
        final studied = subject == null ? 0 : c.studiedTodayFor(subject.id);
        final goal = subject?.goalMinutes ?? 0;
        final progress = goal <= 0 ? 0.0 : (studied + elapsedMinutes) / goal;
        final tasks = c.todayTasks
            .where((t) => !t.done && t.subjectId == subjectId)
            .toList();
        final label = AppText.body(size: 13, weight: FontWeight.w700);

        return CollapsingTitle(
          title: '집중 타이머',
          child: SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '집중 타이머',
                    style: AppText.body(
                      size: 28,
                      weight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Swap(
                        value: c.studiedTodayMinutes,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '오늘 ${minutesLabel(c.studiedTodayMinutes)} / 목표 ${minutesLabel(c.dailyGoalMinutes)}',
                          style: AppText.body(
                            size: 14,
                            color: AppColors.subText,
                          ),
                        ),
                      ),
                      const Spacer(),
                      AnimatedSwitcher(
                        duration: Motion.of(context, Motion.medium),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: ScaleTransition(
                            scale: Tween(begin: 0.8, end: 1.0).animate(a),
                            child: child,
                          ),
                        ),
                        child: running
                            ? _FocusingBadge(
                                key: const ValueKey('on'),
                                color: subject?.color ?? AppColors.strong,
                              )
                            : const SizedBox.shrink(key: ValueKey('off')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('과목', style: label),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in c.subjects)
                        ChoiceChip(
                          label: Text(s.name),
                          selected: s.id == subjectId,
                          showCheckmark: false,
                          selectedColor: s.color,
                          labelStyle: AppText.body(
                            size: 14,
                            weight: FontWeight.w700,
                            color: s.id == subjectId
                                ? Colors.white
                                : AppColors.text,
                          ),
                          onSelected: idle
                              ? (_) => setState(() {
                                  subjectId = s.id;
                                  taskId = null;
                                })
                              : null,
                        ),
                    ],
                  ),
                  if (tasks.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text('할 일 (선택)', style: label),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in tasks)
                          ChoiceChip(
                            label: Text(t.title),
                            selected: t.id == taskId,
                            showCheckmark: false,
                            selectedColor: AppColors.strong,
                            labelStyle: AppText.body(
                              size: 13,
                              color: t.id == taskId
                                  ? Colors.white
                                  : AppColors.text,
                            ),
                            onSelected: idle
                                ? (on) =>
                                      setState(() => taskId = on ? t.id : null)
                                : null,
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 28),
                  Center(
                    child: AnimatedScale(
                      // 집중 중에는 링이 살짝 커져서 상태가 바뀐 걸 알려 줘요.
                      scale: running ? 1.04 : 1.0,
                      duration: Motion.of(
                        context,
                        const Duration(milliseconds: 500),
                      ),
                      curve: Motion.springy,
                      child: ProgressRing(
                        size: 232,
                        strokeWidth: 12,
                        progress: progress,
                        color: subject?.color ?? AppColors.strong,
                        duration: const Duration(milliseconds: 1000),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RollingText(
                              _clock(stopwatch.elapsed),
                              style: AppText.number(
                                size: 44,
                                letterSpacing: -1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              subject == null
                                  ? '과목을 골라 주세요'
                                  : '${subject.name} ${minutesLabel(studied + elapsedMinutes)} / ${minutesLabel(goal)}',
                              style: AppText.body(
                                size: 13,
                                color: AppColors.subText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  _Buttons(
                    idle: idle,
                    running: running,
                    color: subject?.color ?? AppColors.strong,
                    enabled: subject != null,
                    onMain: running ? pause : start,
                    onFinish: finish,
                  ),
                  const SizedBox(height: 28),
                  Text('오늘 과목별 기록', style: label),
                  const SizedBox(height: 8),
                  for (final s in c.subjects)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: s.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(s.name, style: AppText.body(size: 14)),
                          ),
                          Swap(
                            value: c.studiedTodayFor(s.id),
                            alignment: Alignment.centerRight,
                            child: Text(
                              '${minutesLabel(c.studiedTodayFor(s.id))} / ${minutesLabel(s.goalMinutes)}',
                              style: AppText.body(
                                size: 14,
                                color: AppColors.subText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    '타이머는 앱이 켜져 있는 동안만 재요. 앱을 완전히 닫으면 진행 중인 기록은 사라져요.',
                    style: AppText.body(
                      size: 12,
                      color: AppColors.subText,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 시작 전에는 버튼 하나, 시작하면 "끝내기"가 왼쪽에서 펼쳐지며 둘로 나뉘어요.
class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.idle,
    required this.running,
    required this.color,
    required this.enabled,
    required this.onMain,
    required this.onFinish,
  });

  final bool idle;
  final bool running;
  final Color color;
  final bool enabled;
  final VoidCallback onMain;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, const Duration(milliseconds: 420));
    return LayoutBuilder(
      builder: (context, c) {
        final half = (c.maxWidth - 10) / 2;
        return SizedBox(
          height: 52,
          child: Row(
            children: [
              AnimatedContainer(
                duration: duration,
                curve: Motion.emphasized,
                width: idle ? 0 : half + 10,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: half,
                    maxWidth: half,
                    child: AnimatedOpacity(
                      opacity: idle ? 0 : 1,
                      duration: duration,
                      child: OutlinedButton(
                        onPressed: idle ? null : onFinish,
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size(half, 52),
                        ),
                        child: Text(
                          '끝내기',
                          style: AppText.body(
                            size: 15,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Pressable(
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: color),
                    duration: Motion.of(context, Motion.medium),
                    builder: (context, bg, child) => FilledButton(
                      onPressed: enabled ? onMain : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: bg,
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: child,
                    ),
                    child: Swap(
                      value: running ? 'pause' : (idle ? 'start' : 'resume'),
                      child: Text(
                        running ? '일시정지' : (idle ? '시작' : '계속'),
                        style: AppText.body(
                          size: 15,
                          weight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// "집중 중" 표시: 점이 숨 쉬듯 천천히 밝아졌다 어두워져요.
class _FocusingBadge extends StatefulWidget {
  const _FocusingBadge({super.key, required this.color});

  final Color color;

  @override
  State<_FocusingBadge> createState() => _FocusingBadgeState();
}

class _FocusingBadgeState extends State<_FocusingBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      pulse.value = 1;
    } else if (!pulse.isAnimating) {
      pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FadeTransition(
          opacity: Tween(
            begin: 0.25,
            end: 1.0,
          ).animate(CurvedAnimation(parent: pulse, curve: Curves.easeInOut)),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '집중 중',
          style: AppText.body(
            size: 13,
            weight: FontWeight.w700,
            color: widget.color,
          ),
        ),
      ],
    );
  }
}
