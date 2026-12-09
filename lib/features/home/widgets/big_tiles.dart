import 'package:material_ui/material_ui.dart';

import '../../../design/motion.dart';
import '../../../design/tokens.dart';
import '../../../design/typography.dart';
import '../../../design/widgets/progress_ring.dart';
import '../../../design/widgets/square_tile.dart';
import '../../../domain/condition_score.dart';
import '../../../domain/focus_window.dart';
import '../../../domain/format.dart';
import '../../../domain/models.dart';
import 'now_card.dart';

/// 컨디션: 검은 타일, 점수 링.
class ConditionTile extends StatelessWidget {
  const ConditionTile({
    super.key,
    required this.size,
    required this.condition,
    required this.accent,
    this.prompt,
    this.onTap,
    this.height,
  });

  final double size;

  /// 주면 얇은 가로형(링 왼쪽, 글 오른쪽)으로 그려요.
  final double? height;
  final ConditionResult condition;
  final Color accent;

  /// 건강앱을 아직 쓸 수 없을 때 점수 대신 보여 줄 말(예: "건강 앱 연결").
  final String? prompt;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final prompt = this.prompt;
    final score = prompt == null ? condition.score : null;
    final summary = prompt ?? condition.summary;
    final h = height;
    final ring = h == null ? (size * 0.48).clamp(64.0, 96.0) : (h - AppSpace.bigTilePadding * 2).clamp(40.0, 60.0);
    final ringWidget = ProgressRing(
      size: ring,
      value: (score ?? 0) / 100,
      strokeWidth: ring * 0.095,
      color: accent,
      trackColor: AppColors.trackOnStrong,
      child: prompt != null
          ? Icon(Icons.add_link_rounded, size: ring * 0.36, color: AppColors.onStrong)
          : (score == null
                ? Text('—', style: AppType.number(ring * 0.36, color: AppColors.onStrong))
                : CountUp(
                    value: score,
                    style: AppType.number(ring * 0.36, color: AppColors.onStrong),
                    duration: const Duration(milliseconds: 1100),
                  )),
    );
    final label = Row(
      children: [
        Icon(Icons.monitor_heart_outlined, size: 16, color: accent),
        const SizedBox(width: 6),
        Flexible(
          child: Text('컨디션', style: AppType.text(13, color: AppColors.onStrongMuted), maxLines: 1),
        ),
      ],
    );
    final summaryText = Swap(
      value: summary,
      alignment: Alignment.centerLeft,
      child: Text(
        summary,
        style: AppType.text(14, weight: FontWeight.w700, color: AppColors.onStrong),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return SquareTile(
      size: size,
      height: h,
      color: AppColors.strong,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: score == null ? '컨디션, $summary' : '컨디션 $score점, $summary',
      child: ExcludeSemantics(
        child: h != null
            ? Row(
                children: [
                  ringWidget,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label,
                        const SizedBox(height: 4),
                        // 짧은 말이라 한 줄로 두고, 칸이 모자라면 줄 바꿈 대신 조금 줄여요("평소와 비/슷해요" 방지).
                        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: summaryText),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  label,
                  Center(child: ringWidget),
                  summaryText,
                ],
              ),
      ),
    );
  }
}

/// 지금 할 일: 과목 색 정사각 타일(타이머 탭). 누르면 그 할 일로 타이머를 재요.
///
/// 홈은 화면 폭 전체의 얇은 [NowCard]를 써요.
class NowTile extends StatelessWidget {
  const NowTile({
    super.key,
    required this.size,
    required this.task,
    required this.subject,
    required this.emptyText,
    this.isFocusTime = false,
    this.onTap,
  });

  final double size;
  final StudyTask? task;
  final Subject? subject;
  final bool isFocusTime;

  /// 할 일이 있을 때 누르면(타이머 시작).
  final VoidCallback? onTap;

  /// 할 일이 없을 때 보여 줄 말.
  final String emptyText;

  static const _button = 40.0;

  @override
  Widget build(BuildContext context) {
    final t = task;
    // 분류가 없는 할 일도 지금 할 일이에요(분류 색 대신 진한 색).
    final s = subject;
    if (t == null) {
      return SquareTile(
        size: size,
        color: AppColors.tile,
        radius: AppRadius.bigTile,
        padding: AppSpace.bigTilePadding,
        semanticLabel: '지금 할 일 없음, ${emptyText.replaceAll('\n', ' ')}',
        child: ExcludeSemantics(
          child: Center(
            // 줄은 문구의 줄바꿈대로 두고, 큰 글씨에서 칸이 모자라면 통째로 줄여요.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                emptyText,
                textAlign: TextAlign.center,
                style: AppType.text(17, weight: FontWeight.w700),
              ),
            ),
          ),
        ),
      );
    }
    final main = s?.palette.main ?? AppColors.strong;
    final start = t.start;
    return SquareTile(
      size: size,
      color: main,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: [
        '지금 할 일',
        ?s?.name,
        t.title,
        if (start != null) '${Fmt.time(start)} 시작',
        if (isFocusTime) '집중이 잘 되는 시간',
      ].join(', '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.onStrong,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    '지금',
                    style: AppType.text(12, weight: FontWeight.w700, color: main),
                  ),
                ),
                const Spacer(),
                if (isFocusTime) const Icon(Icons.bolt, size: 18, color: AppColors.onStrong),
              ],
            ),
            Flexible(
              child: ScaleDownBox(
                width: size - AppSpace.bigTilePadding * 2,
                alignment: Alignment.centerLeft,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (s != null) ...[
                      Text(s.name, style: AppType.text(13, color: AppColors.onStrong.withValues(alpha: 0.85))),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      s == null ? t.title : shortTitle(t.title, s.name),
                      style: AppType.text(22, weight: FontWeight.w800, color: AppColors.onStrong),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: _button,
              child: Row(
                children: [
                  if (start != null) Text(Fmt.time(start), style: AppType.number(16, color: AppColors.onStrong)),
                  const Spacer(),
                  Container(
                    width: _button,
                    height: _button,
                    decoration: const BoxDecoration(color: AppColors.onStrong, shape: BoxShape.circle),
                    child: Icon(Icons.play_arrow_rounded, color: main, size: 22),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 집중 시간대: 내 기록으로 계산한 시간대별 막대.
class FocusTile extends StatelessWidget {
  const FocusTile({
    super.key,
    required this.size,
    required this.focus,
    required this.minutesByHour,
    required this.nowHour,
    required this.accent,
    this.onTap,
    this.height,
  });

  final double size;

  /// 주면 얇은 타일(막대 낮게)로 그려요.
  final double? height;
  final FocusWindow? focus;
  final List<int> minutesByHour;
  final int nowHour;
  final Color accent;
  final VoidCallback? onTap;

  /// 막대로 보여 줄 시간 범위(8시~23시).
  static const firstHour = 8;
  static const lastHour = 23;

  @override
  Widget build(BuildContext context) {
    final f = focus;
    final hours = [for (var h = firstHour; h <= lastHour; h++) h];
    final maxMinutes = hours.map((h) => minutesByHour[h]).fold<int>(1, (a, b) => a > b ? a : b);
    final slim = height != null;
    return SquareTile(
      size: size,
      height: height,
      color: AppColors.tile,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: f == null ? '집중 시간대, 아직 기록이 없어요' : '집중 시간대 ${f.startHour}시부터 ${f.endHour}시',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('집중 시간대', style: AppType.text(13, weight: FontWeight.w700), maxLines: 1),
            // 좁은 폰·큰 글씨에서도 두 줄로 넘어가지 않고 한 줄 안에서 작아져요.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Swap(
                  value: f?.label ?? '',
                  alignment: Alignment.centerLeft,
                  child: Text(
                    f?.label ?? '기록 모으는 중',
                    maxLines: 1,
                    style: f == null
                        ? AppType.text(15, weight: FontWeight.w700, color: AppColors.inkMuted)
                        : AppType.number(slim ? 20 : 24),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: slim ? 22 : 56,
              // 처음 보일 때 막대가 왼쪽(아침)부터 차례로 자라요.
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Motion.of(context, const Duration(milliseconds: 1100)),
                builder: (context, grow, _) => Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < hours.length; i++) ...[
                      Expanded(
                        child: _Bar(
                          ratio: (minutesByHour[hours[i]] / maxMinutes).clamp(0.08, 1.0),
                          grow: Motion.emphasized.transform(((grow - i * 0.035) / 0.45).clamp(0.0, 1.0)),
                          color: hours[i] == nowHour
                              ? accent
                              : (f != null && f.containsHour(hours[i]) ? AppColors.strong : AppColors.barIdle),
                        ),
                      ),
                      if (i != hours.length - 1) const SizedBox(width: 3),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 집중 시간대 막대 하나. 값이 바뀌면 그 높이로, 색이 바뀌면 그 색으로 부드럽게 옮겨 가요.
class _Bar extends StatelessWidget {
  const _Bar({required this.ratio, required this.grow, required this.color});

  final double ratio;
  final double grow;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: ratio),
      duration: Motion.of(context, Motion.medium),
      curve: Motion.emphasized,
      builder: (context, r, child) => FractionallySizedBox(heightFactor: r * grow, child: child),
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.medium),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
    );
  }
}
