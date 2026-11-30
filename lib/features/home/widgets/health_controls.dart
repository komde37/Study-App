import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/motion.dart';
import '../../../design/tokens.dart';
import '../../../design/typography.dart';
import '../../../domain/condition_score.dart';
import '../../../domain/models.dart';
import 'small_tiles.dart';

/// 홈의 건강 모듈(확정 시안): iOS 제어센터처럼 세로 막대 2개(수면, 운동), 원형 2개(걸음, 회복),
/// 알약 1개(건강 앱). 막대 안의 "평소" 선이 내 평소(최근 4주) 기준이에요.
class HealthControls extends StatelessWidget {
  const HealthControls({
    super.key,
    required this.unit,
    required this.health,
    required this.condition,
    required this.status,
    this.entrance,
    this.onTap,
  });

  /// 작은 타일 한 변.
  final double unit;
  final DailyHealth health;
  final ConditionResult condition;

  /// 알약 아래 줄(연결 안내나 기준 상태).
  final String status;

  /// 첫 화면에서 순서대로 떠오르게 할 때.
  final Animation<double>? entrance;
  final VoidCallback? onTap;

  /// 막대 꼭대기가 뜻하는 값: 수면 12시간, 운동 60분.
  static const sleepScale = 12 * 60.0;
  static const workoutScale = 60.0;

  Widget _in(int i, Widget child) {
    final e = entrance;
    return e == null ? child : StaggerIn(animation: e, index: i, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final usual = condition.usual;
    return SizedBox(
      height: unit * 2 + AppSpace.gap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: unit,
            child: _in(
              6,
              _HealthSlider(
                kind: HealthKind.sleep,
                value: health.sleepMinutes,
                usual: usual.sleep,
                scale: sleepScale,
                trend: condition.sleepTrend,
                tint: const Color(0xFFA5B4FC),
                onTap: onTap,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.gap),
          SizedBox(
            width: unit,
            child: _in(
              7,
              _HealthSlider(
                kind: HealthKind.workout,
                value: health.workoutMinutes,
                usual: usual.workout,
                scale: workoutScale,
                trend: condition.workoutTrend,
                tint: const Color(0xFFFFB020),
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
                      _in(
                        8,
                        _HealthCircle(
                          size: unit,
                          kind: HealthKind.steps,
                          value: health.steps,
                          trend: condition.stepsTrend,
                          onTap: onTap,
                        ),
                      ),
                      const SizedBox(width: AppSpace.gap),
                      _in(
                        9,
                        _HealthCircle(
                          size: unit,
                          kind: HealthKind.recovery,
                          value: health.hrv,
                          trend: condition.recoveryTrend,
                          onTap: onTap,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.gap),
                SizedBox(
                  height: unit,
                  child: _in(10, _HealthPill(status: status, onTap: onTap)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 세로 막대: 아래에서 검게 차오르고, 안쪽 선이 평소 기준이에요.
class _HealthSlider extends StatelessWidget {
  const _HealthSlider({
    required this.kind,
    required this.value,
    required this.usual,
    required this.scale,
    required this.trend,
    required this.tint,
    this.onTap,
  });

  final HealthKind kind;
  final double? value;
  final double? usual;
  final double scale;
  final Trend? trend;
  final Color tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final valueText = healthValueText(kind, value, trend);
    return Semantics(
      button: onTap != null,
      label: '${kind.spokenLabel} $valueText, ${healthTrendWords(trend)}',
      excludeSemantics: true,
      // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, c) => TweenAnimationBuilder<double>(
          // 처음엔 바닥에서 차오르고, 값이 바뀌면 그 높이까지 부드럽게 움직여요.
          tween: Tween(begin: 0, end: ((value ?? 0) / scale).clamp(0.0, 1.0)),
          duration: Motion.of(context, const Duration(milliseconds: 1100)),
          curve: Motion.emphasized,
          builder: (context, ratio, _) => _body(context, c, ratio, valueText),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, BoxConstraints c, double ratio, String valueText) {
    final h = c.maxHeight;
    final w = c.maxWidth;
    final fill = h * ratio;
    final u = usual;
    final base = u == null ? null : h * (u / scale).clamp(0.0, 1.0);
    // "평소" 글씨가 커져도(시스템 글씨 크기) 줄이 잘리지 않게 칸 높이를 글 높이에 맞춰요.
    final tickH = math.max(16.0, MediaQuery.textScalerOf(context).scale(12) * 1.1 + 2);

    // 글씨·선·아이콘을 두 벌 그려서, 검게 찬 부분에는 흰 벌을, 빈 부분에는 검은 벌을 보여요.
    // 채움 경계가 글자 한가운데를 지나도 반은 검게, 반은 희게 갈라져서 늘 읽혀요(iOS 제어센터 막대처럼).
    Widget overlay({required bool onFill}) => Stack(
      children: [
        if (base != null)
          Positioned(
            left: 14,
            right: 10,
            bottom: base - tickH / 2,
            height: tickH,
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      color: onFill ? const Color(0x99FFFFFF) : AppColors.inkFaint,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '평소',
                  style: AppType.text(
                    12,
                    color: onFill ? AppColors.onStrongMuted : AppColors.inkMuted,
                  ).copyWith(height: 1.1),
                ),
              ],
            ),
          ),
        Positioned(
          top: 14,
          left: 6,
          right: 6,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(valueText, style: AppType.number(18, color: onFill ? AppColors.onStrong : AppColors.ink)),
                const SizedBox(height: 2),
                Text(kind.label, style: AppType.text(12, color: onFill ? AppColors.onStrongMuted : AppColors.inkMuted)),
              ],
            ),
          ),
        ),
        Positioned(
          bottom: 18,
          left: 0,
          right: 0,
          child: Icon(kind.icon, size: 24, color: onFill ? tint : AppColors.ink),
        ),
      ],
    );

    final slider = Material(
      color: AppColors.tile,
      shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(w / 2)),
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
            Positioned.fill(
              child: ClipRect(clipper: _Band(0, h - fill), child: overlay(onFill: false)),
            ),
            Positioned.fill(
              child: ClipRect(clipper: _Band(h - fill, h), child: overlay(onFill: true)),
            ),
          ],
        ),
      ),
    );
    return onTap == null ? slider : Pressable(child: slider);
  }
}

/// 원형 버튼: 평소보다 좋으면 제어센터의 켜진 버튼처럼 파랗게 차요.
class _HealthCircle extends StatelessWidget {
  const _HealthCircle({required this.size, required this.kind, required this.value, required this.trend, this.onTap});

  final double size;
  final HealthKind kind;
  final double? value;
  final Trend? trend;
  final VoidCallback? onTap;

  static const _good = Color(0xFF2F5BD8);

  @override
  Widget build(BuildContext context) {
    final good = trend == Trend.up;
    final fg = good ? AppColors.onStrong : AppColors.ink;
    final arrow = switch (trend) {
      Trend.up => Icons.arrow_upward_rounded,
      Trend.flat => Icons.remove_rounded,
      Trend.down => Icons.arrow_downward_rounded,
      null => null,
    };
    final valueText = healthValueText(kind, value, trend);
    final circle = SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(begin: AppColors.tile, end: good ? _good : AppColors.tile),
        duration: Motion.of(context, const Duration(milliseconds: 900)),
        curve: Motion.emphasized,
        builder: (context, bg, child) =>
            Material(color: bg, shape: const CircleBorder(), clipBehavior: Clip.antiAlias, child: child),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(size * 0.14),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(kind.icon, size: 18, color: fg),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(valueText, style: AppType.number(15, color: fg)),
                      if (arrow != null) ...[const SizedBox(width: 2), Icon(arrow, size: 13, color: fg)],
                    ],
                  ),
                  Text(kind.label, style: AppType.text(12, color: good ? const Color(0xFFE8EEFC) : AppColors.inkMuted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      label: '${kind.spokenLabel} $valueText, ${healthTrendWords(trend)}',
      excludeSemantics: true,
      onTap: onTap,
      child: onTap == null ? circle : Pressable(scale: 0.92, child: circle),
    );
  }
}

/// 알약: 건강 앱 연결 상태. 누르면 건강 탭(또는 연결).
class _HealthPill extends StatelessWidget {
  const _HealthPill({required this.status, this.onTap});

  final String status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = Material(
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
                width: 46,
                height: 46,
                decoration: const BoxDecoration(color: AppColors.background, shape: BoxShape.circle),
                child: const Icon(Icons.sync_rounded, size: 22, color: AppColors.ink),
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
                      style: AppType.text(14, weight: FontWeight.w700),
                    ),
                    Swap(
                      value: status,
                      alignment: Alignment.centerLeft,
                      // 좁은 폰(360)에서는 두 줄로 내려써요.
                      child: Text(
                        status,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.text(12, color: AppColors.inkMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      label: '건강 앱, $status',
      excludeSemantics: true,
      onTap: onTap,
      child: onTap == null ? pill : Pressable(child: pill),
    );
  }
}

/// 위에서 [top]부터 [bottom]까지 가로 띠만 보이게 잘라요.
class _Band extends CustomClipper<Rect> {
  const _Band(this.top, this.bottom);

  final double top;
  final double bottom;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, top, size.width, bottom);

  @override
  bool shouldReclip(_Band old) => old.top != top || old.bottom != bottom;
}
