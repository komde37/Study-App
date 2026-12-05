import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/motion.dart';
import '../../../design/tokens.dart';
import '../../../design/typography.dart';
import '../../../design/widgets/progress_ring.dart';

/// 하루의 할 일 수. 날짜 줄 아래 점으로 보여요.
class DayCount {
  const DayCount(this.done, this.total);
  const DayCount.none() : done = 0, total = 0;

  final int done;
  final int total;

  int get left => total - done;
}

/// 이번 주 날짜 7개. 한 칸에 요일, 날짜(링은 그날 공부 목표 달성률), 할 일 점이 한눈에 보여요.
///
/// - 요일 글자: 오늘은 굵게. 달이 바뀌는 1일은 요일 대신 "12월"처럼 달을 보여요.
/// - 점: 남은 할 일은 진한 점, 다 한 할 일은 연한 점(최대 4개, 넘으면 짧은 막대 하나).
/// 처음 보일 때 링이 월요일부터 차례로 차오르고, 누르면 스프링처럼 눌렸다 돌아와요.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.weekStart,
    required this.progress,
    required this.selectedIndex,
    required this.accent,
    required this.onSelect,
    this.today,
    this.counts = const [],
  });

  /// 그 주 월요일.
  final DateTime weekStart;
  final List<double> progress;
  final int selectedIndex;
  final Color accent;
  final ValueChanged<int> onSelect;

  /// 오늘(0시). 이 주에 있으면 굵게 표시해요.
  final DateTime? today;

  /// 요일별 할 일 수(월요일부터). 비어 있으면 점을 그리지 않아요.
  final List<DayCount> counts;

  static const names = ['월', '화', '수', '목', '금', '토', '일'];

  /// 한 칸 높이: 요일(16) + 날짜(36) + 점(10).
  static const height = 64.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: _Day(
                date: DateTime(weekStart.year, weekStart.month, weekStart.day + i),
                weekdayName: names[i],
                progress: i < progress.length ? progress[i] : 0,
                count: i < counts.length ? counts[i] : const DayCount.none(),
                selected: i == selectedIndex,
                isToday: today != null && DateTime(weekStart.year, weekStart.month, weekStart.day + i) == today,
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
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.date,
    required this.weekdayName,
    required this.progress,
    required this.count,
    required this.selected,
    required this.isToday,
    required this.isSunday,
    required this.accent,
    required this.fillDuration,
    required this.onTap,
  });

  final Duration fillDuration;
  final DateTime date;
  final String weekdayName;
  final double progress;
  final DayCount count;
  final bool selected;
  final bool isToday;
  final bool isSunday;
  final Color accent;
  final VoidCallback onTap;

  String get _label {
    final tasks = count.total == 0 ? '할 일 없음' : '할 일 ${count.total}개 중 ${count.done}개 완료';
    return '${date.month}월 ${date.day}일 $weekdayName요일${isToday ? ', 오늘' : ''}, $tasks, '
        '공부 목표 ${(progress * 100).round()}%';
  }

  @override
  Widget build(BuildContext context) {
    final numberColor = selected ? AppColors.onStrong : (isSunday ? AppColors.sunday : AppColors.ink);
    final firstOfMonth = date.day == 1;
    final top = firstOfMonth ? '${date.month}월' : weekdayName;
    final topColor = isSunday && !firstOfMonth
        ? AppColors.sunday
        : (isToday || firstOfMonth ? AppColors.ink : AppColors.inkMuted);
    return Semantics(
      button: true,
      selected: selected,
      label: _label,
      excludeSemantics: true,
      // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
      onTap: onTap,
      child: Pressable(
        scale: 0.9,
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 16,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    top,
                    style: AppType.text(
                      12,
                      weight: isToday || firstOfMonth ? FontWeight.w800 : FontWeight.w500,
                      color: topColor,
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
              SizedBox(
                height: 38,
                child: Center(
                  child: ProgressRing(
                    size: 36,
                    value: progress,
                    strokeWidth: 2.5,
                    duration: fillDuration,
                    color: selected ? accent : AppColors.strong,
                    trackColor: isToday && !selected ? AppColors.barIdle : AppColors.divider,
                    fill: selected ? AppColors.strong : AppColors.background,
                    child: TweenAnimationBuilder<Color?>(
                      tween: ColorTween(end: numberColor),
                      duration: Motion.of(context, Motion.short),
                      builder: (context, color, _) => FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${date.day}',
                          style: AppType.number(
                            14,
                            weight: isToday || selected ? FontWeight.w700 : FontWeight.w500,
                            color: color ?? numberColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 10,
                child: Center(
                  child: _Dots(count: count, accent: accent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 남은 할 일은 진한 점, 다 한 할 일은 연한 점. 4개가 넘으면 막대 하나(남은 게 있으면 진하게).
class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.accent});

  final DayCount count;
  final Color accent;

  static const _max = 4;

  @override
  Widget build(BuildContext context) {
    if (count.total == 0) return const SizedBox.shrink();
    if (count.total > _max) {
      return CustomPaint(
        size: const Size(26, 6),
        painter: _DotPainter(left: count.left == 0 ? 0 : 1, done: count.left == 0 ? 1 : 0, bar: true),
      );
    }
    return CustomPaint(
      size: Size(count.total * 7.0 - 2, 5),
      painter: _DotPainter(left: count.left, done: count.done),
    );
  }
}

class _DotPainter extends CustomPainter {
  const _DotPainter({required this.left, required this.done, this.bar = false});

  final int left;
  final int done;

  /// 할 일이 많으면 점 대신 짧은 막대 하나(남은 게 있으면 진하게).
  final bool bar;

  @override
  void paint(Canvas canvas, Size size) {
    final dark = Paint()..color = AppColors.strong;
    final faint = Paint()..color = AppColors.barIdle;
    if (bar) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2)),
        left > 0 ? dark : faint,
      );
      return;
    }
    const r = 2.5;
    var x = r;
    for (var i = 0; i < left + done; i++) {
      canvas.drawCircle(Offset(x, size.height / 2), r, i < left ? dark : faint);
      x += 7;
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => old.left != left || old.done != done || old.bar != bar;
}
