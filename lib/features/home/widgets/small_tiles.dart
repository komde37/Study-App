import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../../design/typography.dart';
import '../../../design/widgets/progress_ring.dart';
import '../../../design/widgets/square_tile.dart';
import '../../../domain/format.dart';
import '../../../domain/models.dart';

enum HealthKind {
  sleep('수면', Icons.bedtime_outlined),
  // 좁은 타일에서 두 줄이 되지 않게 화면에는 "운동"만, 읽어 주기는 "어제 운동"으로 해요.
  workout('운동', Icons.local_fire_department_outlined, spoken: '어제 운동'),
  steps('걸음', Icons.directions_walk),
  recovery('회복', Icons.favorite_border);

  const HealthKind(this.label, this.icon, {this.spoken});
  final String label;
  final IconData icon;

  /// 화면 읽기 프로그램이 읽는 이름. 없으면 [label].
  final String? spoken;

  String get spokenLabel => spoken ?? label;
}

/// 건강 값을 화면에 보이는 글로. 값이 없으면 "—".
String healthValueText(HealthKind kind, double? value, Trend? trend) {
  final v = value;
  if (v == null) return '—';
  return switch (kind) {
    HealthKind.sleep => Fmt.hoursMinutes(v),
    HealthKind.workout => Fmt.duration(v),
    HealthKind.steps => Fmt.steps(v),
    // HRV 숫자는 사람마다 기준이 달라 의미가 적어서, 평소 대비 말로 보여 줘요.
    HealthKind.recovery => switch (trend) {
      Trend.up => '좋음',
      Trend.flat => '보통',
      Trend.down => '낮음',
      null => '—',
    },
  };
}

/// 평소 대비를 말로(화면 읽기용).
String healthTrendWords(Trend? trend) => switch (trend) {
  Trend.up => '평소보다 높음',
  Trend.flat => '평소와 비슷',
  Trend.down => '평소보다 낮음',
  null => '평소 기준 없음',
};

/// 건강 작은 타일: 아이콘, 평소 대비 화살표, 값, 이름.
class HealthTile extends StatelessWidget {
  const HealthTile({
    super.key,
    required this.size,
    required this.kind,
    required this.value,
    required this.trend,
    this.onTap,
  });

  final double size;
  final HealthKind kind;
  final double? value;
  final Trend? trend;
  final VoidCallback? onTap;

  String get _valueText => healthValueText(kind, value, trend);
  String get _trendWords => healthTrendWords(trend);

  @override
  Widget build(BuildContext context) {
    final trendIcon = switch (trend) {
      Trend.up => Icons.arrow_upward_rounded,
      Trend.down => Icons.arrow_downward_rounded,
      Trend.flat => Icons.remove_rounded,
      null => null,
    };
    return SquareTile(
      size: size,
      color: AppColors.tile,
      radius: AppRadius.smallTile,
      padding: AppSpace.smallTilePadding,
      onTap: onTap,
      semanticLabel: '${kind.spokenLabel} $_valueText, $_trendWords',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(kind.icon, size: 18, color: AppColors.ink),
                const Spacer(),
                if (trendIcon != null)
                  Icon(trendIcon, size: 14, color: trend == Trend.flat ? AppColors.inkFaint : AppColors.ink),
              ],
            ),
            TileFooter(
              children: [
                Text(_valueText, style: AppType.number(17)),
                Text(kind.label, style: AppType.text(12, color: AppColors.inkMuted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 분류 작은 타일: 분류 색 바탕, 오늘 진행 링. 하루 집중 목표가 없는 분류([progress]가 null)는
/// 다 찬 링(100) 대신 오늘 잰 시간만 보여요.
class SubjectTile extends StatelessWidget {
  const SubjectTile({
    super.key,
    required this.size,
    required this.subject,
    required this.progress,
    this.minutes = 0,
    required this.selected,
    required this.onTap,
    this.onLongPress,
    this.actionLabel = '할 일 보기',
  });

  final double size;
  final Subject subject;

  /// 오늘 목표 대비(0~1). 목표가 없으면 null.
  final double? progress;

  /// 오늘 이 분류로 잰 분.
  final int minutes;
  final bool selected;
  final VoidCallback onTap;

  /// 길게 누르면 과목 고치기.
  final VoidCallback? onLongPress;

  /// 화면 읽기 프로그램이 "누르면 무엇을 하는지"로 읽는 말.
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final pct = p == null ? null : (p * 100).round();
    final ring = (size * 0.52).clamp(36.0, 48.0);
    return SquareTile(
      size: size,
      color: subject.palette.tint,
      radius: AppRadius.smallTile,
      padding: 6,
      onTap: onTap,
      onLongPress: onLongPress,
      selected: selected,
      borderColor: selected ? subject.palette.main : null,
      semanticLabel: pct == null
          ? '${subject.name} 오늘 ${Fmt.duration(minutes.toDouble())} 집중, 목표 없음, $actionLabel'
          : '${subject.name} 오늘 $pct%, $actionLabel',
      child: ExcludeSemantics(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            ProgressRing(
              size: ring,
              value: p ?? 0,
              strokeWidth: 5,
              color: subject.palette.main,
              trackColor: AppColors.background,
              // 목표가 없으면 몇 %가 아니라 오늘 집중한 시간(예: 0:42)을 보여줘요. 큰 글씨에서도 링 안에 들어가게 줄여요.
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    pct == null ? Fmt.hoursMinutes(minutes.toDouble()) : '$pct',
                    style: AppType.number(12),
                    maxLines: 1,
                  ),
                ),
              ),
            ),
            Text(
              subject.name,
              style: AppType.text(12, weight: FontWeight.w700, color: subject.palette.main),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
