import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 습관(불렛저널 해빗 트래커, 주간형): 습관마다 이번 주 요일 칸에 한 날을 표시해요.
/// 아직 오지 않은 날은 누를 수 없어요. 습관 이름을 누르면 고치거나 지워요.
class HabitBox extends StatelessWidget {
  const HabitBox({
    super.key,
    required this.habits,
    required this.weekStart,
    required this.today,
    required this.isDone,
    required this.onToggle,
    required this.onEdit,
    required this.onAdd,
  });

  final List<Note> habits;

  /// 보고 있는 주의 월요일.
  final DateTime weekStart;
  final DateTime today;
  final bool Function(String habitId, DateTime day) isDone;
  final void Function(Note habit, DateTime day) onToggle;
  final ValueChanged<Note> onEdit;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 0; i < 7; i++) DateTime(weekStart.year, weekStart.month, weekStart.day + i)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('습관', style: AppType.text(15, weight: FontWeight.w800)),
        ),
        const SizedBox(height: 2),
        Text('한 날을 눌러 표시해요.', style: AppType.text(13, color: AppColors.inkMuted)),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: ShapeDecoration(
            color: AppColors.tile,
            shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(AppRadius.smallTile)),
          ),
          child: Column(
            children: [
              for (final h in habits) ...[
                _HabitRow(
                  habit: h,
                  days: days,
                  today: today,
                  isDone: (d) => isDone(h.id, d),
                  onToggle: (d) => onToggle(h, d),
                  onEdit: () => onEdit(h),
                ),
                const ColoredBox(
                  color: AppColors.background,
                  child: SizedBox(height: 1, width: double.infinity),
                ),
              ],
              Semantics(
                button: true,
                label: '습관 더하기',
                excludeSemantics: true,
                onTap: onAdd,
                child: InkWell(
                  onTap: onAdd,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          const Icon(Icons.add_rounded, size: 20, color: AppColors.inkMuted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '습관 더하기',
                              style: AppType.text(14, weight: FontWeight.w600, color: AppColors.inkMuted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({
    required this.habit,
    required this.days,
    required this.today,
    required this.isDone,
    required this.onToggle,
    required this.onEdit,
  });
  final Note habit;
  final List<DateTime> days;
  final DateTime today;
  final bool Function(DateTime day) isDone;
  final ValueChanged<DateTime> onToggle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final count = days.where(isDone).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: '${habit.body}, 습관, 이번 주 $count일, 고치기',
            excludeSemantics: true,
            onTap: onEdit,
            child: InkWell(
              onTap: onEdit,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          habit.body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.text(14, weight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$count/7',
                        style: AppType.text(13, weight: FontWeight.w700, color: AppColors.inkMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final d in days)
                Expanded(
                  child: _HabitCell(
                    label: '${habit.body} ${Fmt.weekday(d)}',
                    letter: Fmt.weekdayShort(d),
                    done: isDone(d),
                    today: d == today,
                    future: d.isAfter(today),
                    onTap: () => onToggle(d),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 요일 칸 하나. 한 날은 까맣게 채워요.
class _HabitCell extends StatelessWidget {
  const _HabitCell({
    required this.label,
    required this.letter,
    required this.done,
    required this.today,
    required this.future,
    required this.onTap,
  });
  final String label;
  final String letter;
  final bool done;
  final bool today;
  final bool future;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = future ? '아직 안 온 날' : (done ? '함' : '안 함');
    final circle = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? AppColors.strong : AppColors.background,
        border: today && !done ? Border.all(color: AppColors.ink, width: 1.5) : null,
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          letter,
          style: AppType.text(
            13,
            weight: FontWeight.w700,
            color: done ? AppColors.onStrong : (future ? AppColors.inkFaint : AppColors.inkMuted),
          ),
        ),
      ),
    );
    return Semantics(
      button: !future,
      selected: done,
      label: '$label, $state',
      excludeSemantics: true,
      onTap: future ? null : onTap,
      child: InkWell(
        onTap: future ? null : onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(height: 44, child: Center(child: circle)),
      ),
    );
  }
}
