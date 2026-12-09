import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../design/widgets/square_tile.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../../domain/schedule_changes.dart';

/// "일정 변경": 캘린더 일정이 옮겨져서 붙어 있던 할 일을 어떻게 할지 골라요.
///
/// 할 일마다 고를 것을 작은 타일로 늘어놓고, 고른 타일은 검게 칠해요.
/// 처음에는 추천(따라가기, 늦은 밤이면 다음 날로)을 골라 두지만, 바꾸는 건 "고른 대로 바꾸기"를 눌러야 해요.
class ScheduleChangeScreen extends StatefulWidget {
  const ScheduleChangeScreen({
    super.key,
    required this.changes,
    required this.today,
    required this.subjectOf,
    required this.onApply,
  });

  final List<ScheduleChange> changes;
  final DateTime today;
  final Subject? Function(String? id) subjectOf;
  final Future<void> Function(Map<String, ChangeChoice> choices) onApply;

  @override
  State<ScheduleChangeScreen> createState() => _ScheduleChangeScreenState();
}

class _ScheduleChangeScreenState extends State<ScheduleChangeScreen> {
  late final Map<String, ChangeChoice> _choices = {for (final c in widget.changes) c.task.id: c.choices.first};
  bool _saving = false;

  Future<void> _apply() async {
    setState(() => _saving = true);
    try {
      await widget.onApply(Map.of(_choices));
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 화면 폭에서 바로 구해요(페이지를 LayoutBuilder로 감싸면 움직이는 위젯 때문에 매 프레임 다시 배치돼요).
    final grid = TileGrid.of(context);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Builder(
          builder: (context) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, AppSpace.screenX, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: '나중에',
                        icon: const Icon(Icons.close_rounded, color: AppColors.ink),
                        onPressed: () => Navigator.pop(context, false),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(AppSpace.screenX, 0, AppSpace.screenX, 16),
                    children: [
                      Text('일정이 바뀌었어요', style: AppType.text(22, weight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text('붙여 둔 할 일을 어떻게 할지 골라 주세요.', style: AppType.text(14, color: AppColors.inkMuted)),
                      for (final c in widget.changes) ...[
                        const SizedBox(height: 22),
                        _ChangeBlock(
                          change: c,
                          today: widget.today,
                          subject: widget.subjectOf(c.task.subjectId),
                          tileSize: grid.small,
                          selected: _choices[c.task.id]!,
                          onSelect: (choice) => setState(() => _choices[c.task.id] = choice),
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.screenX, 8, AppSpace.screenX, 12),
                  child: AppButton(label: _saving ? '바꾸는 중' : '고른 대로 바꾸기', onPressed: _saving ? null : _apply),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ChangeBlock extends StatelessWidget {
  const _ChangeBlock({
    required this.change,
    required this.today,
    required this.subject,
    required this.tileSize,
    required this.selected,
    required this.onSelect,
  });

  final ScheduleChange change;
  final DateTime today;
  final Subject? subject;
  final double tileSize;
  final ChangeChoice selected;
  final ValueChanged<ChangeChoice> onSelect;

  String get _what {
    final link = change.task.link!;
    return switch (change) {
      EventMoved(:final event) =>
        '${link.eventTitle} ${Fmt.when(link.eventStart, today)} → ${Fmt.when(event.start, today)}',
      EventGone() => '${link.eventTitle} 일정을 캘린더에서 찾을 수 없어요',
    };
  }

  @override
  Widget build(BuildContext context) {
    final task = change.task;
    final color = subject?.palette.main ?? AppColors.inkMuted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                task.title,
                style: AppType.text(17, weight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(_what, style: AppType.text(13, color: AppColors.inkMuted)),
        if (change case EventMoved(lateNight: true))
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text('따라가면 늦은 밤이라 다음 날로 옮기는 걸 먼저 골라 뒀어요', style: AppType.text(13, color: AppColors.inkMuted)),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: AppSpace.gap,
          runSpacing: AppSpace.gap,
          children: [
            for (final choice in change.choices)
              _OptionTile(
                size: tileSize,
                option: _option(choice),
                selected: choice == selected,
                onTap: () => onSelect(choice),
              ),
          ],
        ),
      ],
    );
  }

  _Option _option(ChangeChoice choice) {
    final c = change;
    final start = c.task.start!;
    return switch ((choice, c)) {
      (ChangeChoice.follow, EventMoved(:final followStart)) => _Option.at(followStart, today, '따라가기'),
      (ChangeChoice.nextDay, EventMoved(:final nextDayStart?)) => _Option.at(nextDayStart, today, '다음 날로'),
      (ChangeChoice.delete, _) => const _Option(top: '할 일', value: '지우기', bottom: '', icon: Icons.delete_outline),
      _ => _Option.at(start, today, '그대로'),
    };
  }
}

class _Option {
  const _Option({required this.top, required this.value, required this.bottom, this.icon});

  _Option.at(DateTime t, DateTime today, this.bottom)
    : top = Fmt.dayName(DateTime(t.year, t.month, t.day), today),
      value = '${t.hour}:${t.minute.toString().padLeft(2, '0')}',
      icon = null;

  final String top;
  final String value;
  final String bottom;
  final IconData? icon;
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.size, required this.option, required this.selected, required this.onTap});

  final double size;
  final _Option option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onStrong : AppColors.ink;
    final muted = selected ? AppColors.onStrongMuted : AppColors.inkMuted;
    return SquareTile(
      size: size,
      color: selected ? AppColors.strong : AppColors.tile,
      radius: AppRadius.smallTile,
      padding: 8,
      onTap: onTap,
      selected: selected,
      semanticLabel: [option.top, option.value, option.bottom].where((s) => s.isNotEmpty).join(' '),
      child: ExcludeSemantics(
        child: ScaleDownBox(
          width: size - 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                option.top,
                style: AppType.text(12, weight: FontWeight.w600, color: muted),
                maxLines: 1,
              ),
              const SizedBox(height: 2),
              if (option.icon != null)
                Icon(option.icon, size: 20, color: fg)
              else
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(option.value, style: AppType.number(17, color: fg), maxLines: 1),
                ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  option.icon != null ? option.value : option.bottom,
                  style: AppType.text(12, weight: FontWeight.w700, color: fg),
                  maxLines: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
