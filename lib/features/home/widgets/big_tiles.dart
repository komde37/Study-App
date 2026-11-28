import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';
import '../../../design/typography.dart';
import '../../../design/widgets/progress_ring.dart';
import '../../../design/widgets/square_tile.dart';
import '../../../domain/condition_score.dart';
import '../../../domain/focus_window.dart';
import '../../../domain/format.dart';
import '../../../domain/models.dart';
import '../home_state.dart';

/// 컨디션: 검은 타일, 점수 링.
class ConditionTile extends StatelessWidget {
  const ConditionTile({
    super.key,
    required this.size,
    required this.condition,
    required this.accent,
    this.prompt,
    this.onTap,
  });

  final double size;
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
    final ring = (size * 0.48).clamp(64.0, 96.0);
    return SquareTile(
      size: size,
      color: AppColors.strong,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: score == null ? '컨디션, $summary' : '컨디션 $score점, $summary',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(Icons.monitor_heart_outlined, size: 16, color: accent),
                const SizedBox(width: 6),
                Text('컨디션', style: AppType.text(13, color: AppColors.onStrongMuted)),
              ],
            ),
            Center(
              child: ProgressRing(
                size: ring,
                value: (score ?? 0) / 100,
                strokeWidth: ring * 0.095,
                color: accent,
                trackColor: AppColors.trackOnStrong,
                child: prompt != null
                    ? Icon(Icons.add_link_rounded, size: ring * 0.36, color: AppColors.onStrong)
                    : Text(score?.toString() ?? '—', style: AppType.number(ring * 0.36, color: AppColors.onStrong)),
              ),
            ),
            Text(
              summary,
              style: AppType.text(14, weight: FontWeight.w700, color: AppColors.onStrong),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// 지금 할 일: 과목 색 타일.
class NowTile extends StatelessWidget {
  const NowTile({
    super.key,
    required this.size,
    required this.task,
    required this.subject,
    required this.isFocusTime,
    this.onTap,
    this.emptyText = '오늘 할 일을\n다 했어요',
    this.onEmptyTap,
  });

  final double size;
  final StudyTask? task;
  final Subject? subject;
  final bool isFocusTime;

  /// 할 일이 있을 때 누르면(타이머 시작).
  final VoidCallback? onTap;

  /// 할 일이 없을 때 보여 줄 말과, 누르면 할 일(예: 할 일 추가).
  final String emptyText;
  final VoidCallback? onEmptyTap;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final s = subject;
    if (t == null || s == null) {
      return SquareTile(
        size: size,
        color: AppColors.tile,
        radius: AppRadius.bigTile,
        padding: AppSpace.bigTilePadding,
        onTap: onEmptyTap,
        semanticLabel: '지금 할 일 없음, ${emptyText.replaceAll('\n', ' ')}',
        child: ExcludeSemantics(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (onEmptyTap != null) ...[
                const Icon(Icons.add_circle_rounded, size: 32, color: AppColors.ink),
                const SizedBox(height: 8),
              ],
              // 줄은 문구의 줄바꿈대로 두고, 큰 글씨에서 칸이 모자라면 통째로 줄여요.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  emptyText,
                  textAlign: TextAlign.center,
                  style: AppType.text(17, weight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final main = s.palette.main;
    final start = t.start;
    return SquareTile(
      size: size,
      color: main,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: [
        '지금 할 일',
        s.name,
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
                    Text(s.name, style: AppType.text(13, color: AppColors.onStrong.withValues(alpha: 0.85))),
                    const SizedBox(height: 2),
                    Text(
                      _shortTitle(t.title, s.name),
                      style: AppType.text(22, weight: FontWeight.w800, color: AppColors.onStrong),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
            Row(
              children: [
                if (start != null) Text(Fmt.time(start), style: AppType.number(16, color: AppColors.onStrong)),
                const Spacer(),
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(color: AppColors.onStrong, shape: BoxShape.circle),
                  child: Icon(Icons.play_arrow_rounded, color: main, size: 22),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// "행정법 기출 2회독"처럼 과목 이름으로 시작하면 위에 과목이 이미 있으니 빼요.
  static String _shortTitle(String title, String subjectName) {
    if (title.startsWith('$subjectName ')) return title.substring(subjectName.length + 1);
    return title;
  }
}

/// 타이머가 도는 중: 과목 색 타일에 지난 시간이 1초마다 바뀌어요. 누르면 멈춰요.
class RunningTile extends StatefulWidget {
  const RunningTile({
    super.key,
    required this.size,
    required this.session,
    required this.subject,
    required this.taskTitle,
    required this.clock,
    required this.onStop,
  });

  final double size;
  final StudySession session;
  final Subject? subject;
  final String? taskTitle;
  final DateTime Function() clock;
  final VoidCallback onStop;

  @override
  State<RunningTile> createState() => _RunningTileState();
}

class _RunningTileState extends State<RunningTile> {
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
    final elapsed = widget.clock().difference(widget.session.start);
    final text = Fmt.elapsed(elapsed);
    return SquareTile(
      size: widget.size,
      color: main,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: widget.onStop,
      semanticLabel: '${s?.name ?? '공부'} 타이머 $text, 누르면 멈춰요',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: AppColors.onStrong, borderRadius: BorderRadius.circular(AppRadius.pill)),
              child: Text(
                '공부 중',
                style: AppType.text(12, weight: FontWeight.w700, color: main),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.taskTitle ?? s?.name ?? '',
                  style: AppType.text(13, color: AppColors.onStrong.withValues(alpha: 0.85)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(text, style: AppType.number(30, color: AppColors.onStrong)),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: AppColors.onStrong, shape: BoxShape.circle),
                child: Icon(Icons.stop_rounded, color: main, size: 22),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 오늘 일정: 남은 할 일과 캘린더 일정. 과목을 고르면 그 과목 할 일.
class AgendaTile extends StatelessWidget {
  const AgendaTile({
    super.key,
    required this.size,
    required this.title,
    required this.doneCount,
    required this.totalCount,
    required this.entries,
    required this.subjectOf,
    required this.onToggle,
    this.onAdd,
    this.onEdit,
    this.emptyText = '남은 일정이 없어요',
    this.calendarPrompt,
    this.onCalendarTap,
    this.day,
  });

  /// 보여 주는 날. 그날 밖으로 이어지는 일정은 그날 몫만 말해요("~9시", "23시~").
  final DateTime? day;

  final double size;
  final String title;
  final int doneCount;
  final int totalCount;
  final List<AgendaEntry> entries;
  final Subject? Function(String id) subjectOf;
  final ValueChanged<String> onToggle;

  /// 머리의 + 버튼. 없으면 버튼을 숨겨요.
  final VoidCallback? onAdd;

  /// 할 일을 길게 누르면 고치기.
  final ValueChanged<String>? onEdit;
  final String emptyText;

  /// 캘린더를 아직 못 읽을 때 맨 아래 줄에 보여 줄 안내. 줄이 남을 때만 보여요.
  final String? calendarPrompt;
  final VoidCallback? onCalendarTap;

  static const _rowHeight = 26.0;
  static const _headerHeight = 20.0;

  @override
  Widget build(BuildContext context) {
    return SquareTile(
      size: size,
      color: AppColors.tile,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      child: LayoutBuilder(
        builder: (context, c) {
          // 제목 줄은 20, 큰 글씨면 글 높이만큼(잘리지 않게).
          final header = math.max(_headerHeight, MediaQuery.textScalerOf(context).scale(13) * 1.25);
          final fit = ((c.maxHeight - header - 6) / _rowHeight).floor().clamp(0, 6);
          final prompt = calendarPrompt;
          final showPrompt = prompt != null && entries.length < fit;
          final shown = entries.take(fit).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: header,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: AppType.text(13, weight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Semantics(
                      label: '$totalCount개 중 $doneCount개 완료',
                      excludeSemantics: true,
                      child: Text(
                        '$doneCount/$totalCount',
                        style: AppType.number(13, weight: FontWeight.w500, color: AppColors.inkMuted),
                      ),
                    ),
                    if (onAdd != null) ...[
                      const SizedBox(width: 6),
                      Semantics(
                        container: true,
                        button: true,
                        label: '할 일 추가',
                        excludeSemantics: true,
                        child: InkResponse(
                          onTap: onAdd,
                          radius: 18,
                          child: const Icon(Icons.add_circle_rounded, size: 20, color: AppColors.ink),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              if (shown.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      emptyText,
                      textAlign: TextAlign.center,
                      style: AppType.text(13, color: AppColors.inkMuted),
                    ),
                  ),
                ),
              for (final e in shown)
                SizedBox(
                  height: _rowHeight,
                  child: _AgendaRow(entry: e, day: day, subjectOf: subjectOf, onToggle: onToggle, onEdit: onEdit),
                ),
              if (showPrompt) ...[
                if (shown.isNotEmpty) const Spacer(),
                SizedBox(
                  height: _rowHeight,
                  child: _PromptRow(label: prompt, onTap: onCalendarTap),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _AgendaRow extends StatelessWidget {
  const _AgendaRow({required this.entry, required this.subjectOf, required this.onToggle, this.onEdit, this.day});

  final AgendaEntry entry;
  final Subject? Function(String id) subjectOf;
  final ValueChanged<String> onToggle;
  final ValueChanged<String>? onEdit;
  final DateTime? day;

  @override
  Widget build(BuildContext context) {
    final event = entry.event;
    if (event != null) {
      return Semantics(
        label: event.allDay
            ? '캘린더 일정 ${event.title}, 종일'
            : '캘린더 일정 ${event.title}, ${Fmt.time(event.start)}부터 ${Fmt.time(event.end)}까지',
        excludeSemantics: true,
        child: Row(
          children: [
            const Icon(Icons.calendar_today_outlined, size: 15, color: AppColors.inkMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${event.title} ${Fmt.span(event.start, event.end, allDay: event.allDay, day: day)}',
                style: AppType.text(13, color: AppColors.inkMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }
    final task = entry.task!;
    final color = subjectOf(task.subjectId)?.palette.main ?? AppColors.inkMuted;
    final edit = onEdit;
    return Semantics(
      checked: task.done,
      label: task.title,
      excludeSemantics: true,
      onTap: () => onToggle(task.id),
      onLongPress: edit == null ? null : () => edit(task.id),
      child: InkWell(
        onTap: () => onToggle(task.id),
        onLongPress: edit == null ? null : () => edit(task.id),
        borderRadius: BorderRadius.circular(6),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: task.done ? color : Colors.transparent,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: color, width: 2),
              ),
              child: task.done ? const Icon(Icons.check, size: 12, color: AppColors.onStrong) : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                task.title,
                style: AppType.text(
                  13,
                  color: task.done ? AppColors.inkFaint : AppColors.ink,
                ).copyWith(decoration: task.done ? TextDecoration.lineThrough : null),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "캘린더 일정 불러오기" 같은 안내 한 줄.
class _PromptRow extends StatelessWidget {
  const _PromptRow({required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Row(
          children: [
            const Icon(Icons.event_available_rounded, size: 16, color: AppColors.ink),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: AppType.text(13, weight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
  });

  final double size;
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
    return SquareTile(
      size: size,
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
            Text('집중 시간대', style: AppType.text(13, weight: FontWeight.w700)),
            Text(
              f?.label ?? '기록 모으는 중',
              style: f == null
                  ? AppType.text(15, weight: FontWeight.w700, color: AppColors.inkMuted)
                  : AppType.number(24),
            ),
            SizedBox(
              height: 56,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final h in hours) ...[
                    Expanded(
                      child: FractionallySizedBox(
                        heightFactor: (minutesByHour[h] / maxMinutes).clamp(0.08, 1.0),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: h == nowHour
                                ? accent
                                : (f != null && f.containsHour(h) ? AppColors.strong : AppColors.barIdle),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                    if (h != lastHour) const SizedBox(width: 3),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
