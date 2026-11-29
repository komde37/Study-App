import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/motion.dart';
import '../../../design/tokens.dart';
import '../../../design/typography.dart';
import '../../../design/widgets/progress_ring.dart';

/// 이번 주 날짜 7개. 링이 그날 공부 목표 달성률이에요.
///
/// 처음 보일 때 링이 월요일부터 차례로 차오르고, 누르면 스프링처럼 눌렸다 돌아와요.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.weekStart,
    required this.progress,
    required this.selectedIndex,
    required this.accent,
    required this.onSelect,
  });

  /// 그 주 월요일.
  final DateTime weekStart;
  final List<double> progress;
  final int selectedIndex;
  final Color accent;
  final ValueChanged<int> onSelect;

  static const _names = ['월', '화', '수', '목', '금', '토', '일'];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: _Day(
              date: weekStart.add(Duration(days: i)),
              weekdayName: _names[i],
              progress: i < progress.length ? progress[i] : 0,
              selected: i == selectedIndex,
              isSunday: i == 6,
              accent: accent,
              // 월요일부터 60ms씩 늦게 끝나서 물결처럼 차올라요.
              fillDuration: Duration(milliseconds: 700 + i * 60),
              onTap: () {
                if (i != selectedIndex) HapticFeedback.selectionClick();
                onSelect(i);
              },
            ),
          ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.date,
    required this.weekdayName,
    required this.progress,
    required this.selected,
    required this.isSunday,
    required this.accent,
    required this.fillDuration,
    required this.onTap,
  });

  final Duration fillDuration;
  final DateTime date;
  final String weekdayName;
  final double progress;
  final bool selected;
  final bool isSunday;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final numberColor = selected ? AppColors.onStrong : (isSunday ? AppColors.sunday : AppColors.ink);
    return Semantics(
      button: true,
      selected: selected,
      label: '${date.month}월 ${date.day}일 $weekdayName요일, 달성 ${(progress * 100).round()}%',
      excludeSemantics: true,
      // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
      onTap: onTap,
      child: Pressable(
        scale: 0.88,
        child: InkResponse(
          onTap: onTap,
          radius: 24,
          child: SizedBox(
            height: 44,
            child: Center(
              child: ProgressRing(
                size: 40,
                value: progress,
                strokeWidth: 3,
                duration: fillDuration,
                color: selected ? accent : AppColors.strong,
                trackColor: AppColors.track,
                fill: selected ? AppColors.strong : AppColors.background,
                child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: numberColor),
                  duration: Motion.of(context, Motion.short),
                  builder: (context, color, _) =>
                      Text('${date.day}', style: AppType.number(14, color: color ?? numberColor)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
