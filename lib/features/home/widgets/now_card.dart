import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/motion.dart';
import '../../../design/tokens.dart';
import '../../../design/typography.dart';
import '../../../domain/format.dart';
import '../../../domain/models.dart';

/// 지금 할 일: 화면 폭 전체를 쓰는 얇은 과목 색 카드.
///
/// 왼쪽에 과목 · 제목 · 시작 시각, 오른쪽에 시작 · 완료 · 미루기 버튼이 늘 보여요(펼치는 단계 없음).
/// 할 일이 없으면 회색 카드로 "오늘 할 일을 추가해요" 같은 말을 보여요.
/// 놓친 할 일만 남았으면([missed]) 그중 가장 최근 것을 "지남" 표시로 보여요. 지금 시작하거나 미룰 수 있어요.
class NowCard extends StatelessWidget {
  const NowCard({
    super.key,
    required this.task,
    required this.subject,
    required this.emptyText,
    this.isFocusTime = false,
    this.missed = false,
    this.onStart,
    this.onDone,
    this.onPostpone,
    this.onEmptyTap,
  });

  final StudyTask? task;
  final Subject? subject;
  final bool isFocusTime;
  final bool missed;
  final VoidCallback? onStart;
  final VoidCallback? onDone;
  final VoidCallback? onPostpone;
  final String emptyText;
  final VoidCallback? onEmptyTap;

  static const minHeight = 88.0;

  @override
  Widget build(BuildContext context) {
    final t = task;
    // 분류가 없는 할 일도 지금 할 일이에요(분류 색 대신 진한 색).
    final s = subject;
    if (t == null) {
      return _Card(
        color: AppColors.tile,
        onTap: onEmptyTap,
        semanticLabel: '지금 할 일 없음, ${emptyText.replaceAll('\n', ' ')}',
        child: Row(
          children: [
            if (onEmptyTap != null) ...[
              const Icon(Icons.add_circle_rounded, size: 28, color: AppColors.ink),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                emptyText.replaceAll('\n', ' '),
                style: AppType.text(16, weight: FontWeight.w700),
                maxLines: 2,
              ),
            ),
          ],
        ),
      );
    }
    final main = s?.palette.main ?? AppColors.strong;
    final start = t.start;
    final meta = [?s?.name, if (start != null) Fmt.time(start)].join(' · ');
    return _Card(
      color: main,
      onTap: onStart,
      semanticLabel: [
        missed ? '지난 할 일' : '지금 할 일',
        ?s?.name,
        t.title,
        if (start != null) missed ? '${Fmt.time(start)} 시작이었어요' : '${Fmt.time(start)} 시작',
        if (isFocusTime) '집중이 잘 되는 시간',
      ].join(', '),
      trailing: [
        if (onStart != null) _Action(icon: Icons.play_arrow_rounded, label: '시작', color: main, onTap: onStart!),
        if (onDone != null) _Action(icon: Icons.check_rounded, label: '완료', color: main, onTap: onDone!),
        if (onPostpone != null) _Action(icon: Icons.update_rounded, label: '미루기', color: main, onTap: onPostpone!),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _Badge(label: missed ? '지남' : '지금', color: main),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  meta,
                  style: AppType.text(13, weight: FontWeight.w600, color: AppColors.onStrong.withValues(alpha: 0.9)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isFocusTime) ...[
                const SizedBox(width: 4),
                const Icon(Icons.bolt, size: 16, color: AppColors.onStrong),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            s == null ? t.title : shortTitle(t.title, s.name),
            style: AppType.text(19, weight: FontWeight.w800, color: AppColors.onStrong),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// "업무 회의 자료"처럼 분류 이름으로 시작하면 위에 분류가 이미 있으니 빼요.
String shortTitle(String title, String subjectName) {
  if (title.startsWith('$subjectName ')) return title.substring(subjectName.length + 1);
  return title;
}

/// 타이머가 도는 중: 지난 시간이 1초마다 바뀌고, 오른쪽 멈춤 버튼(카드 어디를 눌러도 멈춰요).
class RunningCard extends StatefulWidget {
  const RunningCard({
    super.key,
    required this.session,
    required this.subject,
    required this.taskTitle,
    required this.clock,
    required this.onStop,
  });

  final StudySession session;
  final Subject? subject;
  final String? taskTitle;
  final DateTime Function() clock;
  final VoidCallback onStop;

  @override
  State<RunningCard> createState() => _RunningCardState();
}

class _RunningCardState extends State<RunningCard> {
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
    return _Card(
      color: main,
      onTap: widget.onStop,
      semanticLabel: '${s?.name ?? '집중'} 타이머 $text, 누르면 멈춰요',
      trailing: [_Action(icon: Icons.stop_rounded, label: '멈춤', color: main, onTap: widget.onStop, excluded: true)],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _Badge(label: '집중 중', color: main, pulse: true),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  widget.taskTitle ?? s?.name ?? '',
                  style: AppType.text(13, weight: FontWeight.w600, color: AppColors.onStrong.withValues(alpha: 0.9)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            // 바뀐 자리만 한 칸씩 굴러가요. 따로 그리는 층이라 매초 홈 전체를 다시 그리지 않아요.
            child: RepaintBoundary(
              child: RollingText(text, style: AppType.number(28, color: AppColors.onStrong)),
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.color,
    required this.child,
    required this.semanticLabel,
    this.onTap,
    this.trailing = const [],
  });

  final Color color;
  final Widget child;
  final String semanticLabel;
  final VoidCallback? onTap;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(AppRadius.bigTile));
    final body = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: NowCard.minHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.bigTilePadding + 2, 12, 10, 12),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: onTap != null,
                label: semanticLabel,
                excludeSemantics: true,
                onTap: onTap,
                child: child,
              ),
            ),
            if (trailing.isNotEmpty) ...[const SizedBox(width: 6), ...trailing],
          ],
        ),
      ),
    );
    return Pressable(
      scale: 0.98,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: Motion.of(context, Motion.medium),
        curve: Motion.standard,
        builder: (context, c, child) => Material(color: c, shape: shape, clipBehavior: Clip.antiAlias, child: child),
        child: onTap == null ? body : InkWell(onTap: onTap, child: body),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color, this.pulse = false});
  final String label;
  final Color color;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: AppColors.onStrong, borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pulse) ...[Pulse(color: color, size: 6), const SizedBox(width: 4)],
          Text(
            label,
            style: AppType.text(12, weight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

/// 흰 원 버튼 + 아래 이름. 누르는 곳은 원과 이름을 합친 48 이상 칸이에요.
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.excluded = false,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  /// 카드 전체가 같은 동작이면 화면 읽기 프로그램에는 한 번만 알려요.
  final bool excluded;

  @override
  Widget build(BuildContext context) {
    final button = InkResponse(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      radius: 28,
      child: SizedBox(
        width: 52,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(color: AppColors.onStrong, shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: AppType.text(12, weight: FontWeight.w700, color: AppColors.onStrong),
              ),
            ),
          ],
        ),
      ),
    );
    if (excluded) return ExcludeSemantics(child: button);
    return Semantics(button: true, label: label, excludeSemantics: true, onTap: onTap, child: button);
  }
}
