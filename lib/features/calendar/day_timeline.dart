import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 하루의 할 일과 캘린더 일정을 시간순으로 세로로 쌓은 목록(개발 메모: "시간별로 세로로 쌓기").
///
/// 한 줄: 왼쪽 시각 | 과목 색 막대 | 제목과 과목 | 오른쪽 체크. 오늘이면 지금 시각 자리에 선을 그어요.
/// 시각이 없는 할 일과 종일 일정은 아래 "시간 없이"에, 빠른 기록의 메모·생각은 맨 아래 "메모"에 모아요.
/// 다른 날에서 옮겨 온 할 일은 과목 옆에 "수 → 목"이 붙어요.
class DayTimeline extends StatelessWidget {
  const DayTimeline({
    super.key,
    required this.day,
    required this.tasks,
    required this.events,
    required this.subjectOf,
    this.now,
    this.onToggle,
    this.onEdit,
    this.onAdd,
    this.timedLabel,
    this.emptyText = '시간을 정한 일정이 없어요',
    this.notes = const [],
    this.onEditEvent,
    this.onEditNote,
  });

  /// 보여 주는 날(0시).
  final DateTime day;
  final List<StudyTask> tasks;
  final List<CalendarEvent> events;
  final Subject? Function(String? id) subjectOf;

  /// 오늘을 볼 때만 줘요. 지금 선을 그어요.
  final DateTime? now;
  final ValueChanged<StudyTask>? onToggle;
  final ValueChanged<StudyTask>? onEdit;
  final VoidCallback? onAdd;

  /// 시간표 위 이름(예: "오늘 시간표"). 없으면 이름을 달지 않아요.
  final String? timedLabel;

  /// 시각을 정한 줄이 하나도 없을 때 보여 줄 말.
  final String emptyText;

  /// 그날의 메모·생각(시각 없는 앱 일정 포함).
  final List<Note> notes;

  /// 앱에서 적은 일정([CalendarEvent.fromApp])을 눌렀을 때. 휴대폰 캘린더 일정은 눌러도 아무 일 없어요.
  final ValueChanged<CalendarEvent>? onEditEvent;
  final ValueChanged<Note>? onEditNote;

  @override
  Widget build(BuildContext context) {
    final timed = <_Item>[
      for (final t in tasks)
        if (t.start != null) _Item.task(t),
      for (final e in events)
        if (!e.allDay) _Item.event(e),
    ]..sort((a, b) => a.time!.compareTo(b.time!));
    final untimed = <_Item>[
      for (final e in events)
        if (e.allDay) _Item.event(e),
      for (final t in tasks)
        if (t.start == null) _Item.task(t),
    ];
    final n = now;
    // 지금 선은 지금보다 늦게 시작하는 첫 줄 앞에 그어요.
    final nowAt = n == null ? -1 : timed.indexWhere((i) => i.time!.isAfter(n)).let((i) => i < 0 ? timed.length : i);

    Widget row(_Item i) => _Row(
      item: i,
      day: day,
      subject: i.task == null ? null : subjectOf(i.task!.subjectId),
      onTap: switch (i) {
        _Item(task: final t?) when onEdit != null => () => onEdit!(t),
        _Item(event: final e?) when e.fromApp && onEditEvent != null => () => onEditEvent!(e),
        _ => null,
      },
      onToggle: i.task == null || onToggle == null ? null : () => onToggle!(i.task!),
    );
    final add = onAdd == null ? null : _AddRow(onTap: onAdd!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (timedLabel != null) _Label(timedLabel!),
        // 시각 없는 것만 있으면 빈 시간표 덩어리는 빼요.
        if (timed.isNotEmpty || untimed.isEmpty)
          _Group(
            children: [
              for (var i = 0; i < timed.length; i++) ...[if (i == nowAt) _NowLine(now: n!), row(timed[i])],
              if (nowAt == timed.length && n != null && timed.isNotEmpty) _NowLine(now: n),
              if (timed.isEmpty) _Empty(emptyText),
              if (untimed.isEmpty) ?add,
            ],
          ),
        if (untimed.isNotEmpty) ...[
          if (timed.isNotEmpty || timedLabel != null) const _Label('시간 없이') else const SizedBox.shrink(),
          _Group(children: [for (final i in untimed) row(i), ?add]),
        ],
        if (notes.isNotEmpty) ...[
          const _Label('메모'),
          _Group(
            children: [
              for (final n in notes) _NoteRow(note: n, onTap: onEditNote == null ? null : () => onEditNote!(n)),
            ],
          ),
        ],
      ],
    );
  }
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

class _Item {
  const _Item.task(StudyTask this.task) : event = null;
  const _Item.event(CalendarEvent this.event) : task = null;
  final StudyTask? task;
  final CalendarEvent? event;
  DateTime? get time => task?.start ?? event?.start;
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.section, bottom: 6),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppType.text(13, weight: FontWeight.w700, color: AppColors.inkMuted),
      ),
    ),
  );
}

/// 회색 바탕 한 덩어리. 줄 사이는 흰 선 하나.
class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: AppColors.tile,
        shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(AppRadius.smallTile)),
      ),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(AppRadius.smallTile),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const ColoredBox(color: AppColors.background, child: SizedBox(height: 1)),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// 왼쪽 시각 칸 폭. 큰 글씨에서는 글자를 줄여 맞춰요.
const _timeWidth = 50.0;

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.day, required this.subject, this.onTap, this.onToggle});

  final _Item item;
  final DateTime day;
  final Subject? subject;
  final VoidCallback? onTap;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final t = item.task;
    final e = item.event;
    final done = t?.done ?? false;
    final mine = e?.fromApp ?? false;
    final color = e != null
        ? (mine ? AppColors.inkMuted : AppColors.barIdle)
        : (subject?.palette.main ?? AppColors.strong);

    // 시각 칸: 할 일은 시작 시각, 일정은 시작과 끝(하루를 넘으면 "~18시", "23시~").
    final String top;
    String? bottom;
    if (e != null) {
      final span = Fmt.span(e.start, e.end, allDay: e.allDay, day: day);
      if (e.allDay || span.startsWith('~') || span.endsWith('~') || span == '종일') {
        top = span;
      } else {
        top = Fmt.time(e.start);
        bottom = Fmt.time(e.end);
      }
    } else {
      top = t!.start == null ? '' : Fmt.time(t.start!);
    }

    final title = t?.title ?? e!.title;
    final String sub;
    final from = t?.movedFrom;
    final source = mine ? '내 일정' : '캘린더';
    if (e != null) {
      final minutes = e.end.difference(e.start).inMinutes;
      sub = e.allDay || minutes <= 0 ? source : '$source · ${Fmt.duration(minutes.toDouble())}';
    } else {
      sub = [
        subject?.name ?? '할 일',
        if (from != null && t!.onDay != null) Fmt.moved(from, t.onDay!),
        if (t!.link != null) '${t.link!.eventTitle}에 붙음',
      ].join(' · ');
    }
    // 화면의 "~18시", "23시~"는 읽어 줄 때 "18시까지", "23시부터"로.
    final String heardTime;
    if (top.isEmpty) {
      heardTime = '시간 없음';
    } else if (bottom != null) {
      heardTime = '$top부터 $bottom까지';
    } else if (top.startsWith('~')) {
      heardTime = '${top.substring(1)}까지';
    } else if (top.endsWith('~')) {
      heardTime = '${top.substring(0, top.length - 1)}부터';
    } else {
      heardTime = top;
    }
    // 읽어 줄 때는 "수 → 목"을 시각 뒤에 "수요일에서 목요일로 옮김"으로.
    final spokenSub = e != null
        ? ''
        : [subject?.name ?? '할 일', if (t!.link != null) '${t.link!.eventTitle}에 붙음'].join(' · ');
    final onDay = t?.onDay;
    final spokenMove = from != null && onDay != null ? ', ${Fmt.weekday(from)}에서 ${Fmt.weekday(onDay)}로 옮김' : '';
    final spoken = e != null
        ? '${mine ? '내 일정' : '캘린더 일정'} $title, $heardTime'
        : '$spokenSub 할 일 $title, $heardTime$spokenMove${done ? ', 완료' : ''}';

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    container: true,
                    button: onTap != null,
                    label: spoken,
                    excludeSemantics: true,
                    onTap: onTap,
                    child: Row(
                      children: [
                        SizedBox(
                          width: _timeWidth,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (top.isNotEmpty)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    top,
                                    style: top.contains(':')
                                        ? AppType.number(14, color: done ? AppColors.inkFaint : AppColors.ink)
                                        : AppType.text(12, weight: FontWeight.w700, color: AppColors.inkMuted),
                                  ),
                                ),
                              if (bottom != null)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    bottom,
                                    style: AppType.number(12, weight: FontWeight.w500, color: AppColors.inkMuted),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          width: 4,
                          height: bottom == null ? 32 : 38,
                          margin: const EdgeInsets.only(right: 10),
                          decoration: BoxDecoration(
                            color: done ? AppColors.barIdle : color,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.text(
                                  15,
                                  weight: FontWeight.w600,
                                  color: done ? AppColors.inkFaint : AppColors.ink,
                                ).copyWith(decoration: done ? TextDecoration.lineThrough : null),
                              ),
                              Text(
                                sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.text(
                                  12,
                                  color: e != null ? AppColors.inkMuted : (done ? AppColors.inkFaint : color),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (t != null)
                  _Check(done: done, color: color, title: title, onTap: onToggle)
                else
                  const SizedBox(
                    width: 44,
                    child: Icon(Icons.calendar_today_outlined, size: 16, color: AppColors.inkFaint),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 오른쪽 체크. 누르기 쉬운 44×44 칸이에요.
class _Check extends StatelessWidget {
  const _Check({required this.done, required this.color, required this.title, this.onTap});
  final bool done;
  final Color color;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: onTap != null,
      checked: done,
      label: done ? '$title 완료 취소' : '$title 완료',
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.short),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? AppColors.strong : AppColors.background,
                border: Border.all(color: done ? AppColors.strong : color, width: 2),
              ),
              child: done ? const Icon(Icons.check_rounded, size: 15, color: AppColors.onStrong) : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// 메모·생각 한 줄: 불렛저널 기호와 내용.
class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.note, this.onTap});
  final Note note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: onTap != null,
      label: '${note.kind.label} ${note.body}',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: _timeWidth,
                    child: Text(
                      note.kind.mark,
                      style: AppType.text(16, weight: FontWeight.w800, color: AppColors.inkMuted),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      note.body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.text(14, weight: note.kind == NoteKind.idea ? FontWeight.w700 : FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 지금 시각 선.
class _NowLine extends StatelessWidget {
  const _NowLine({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '지금 ${Fmt.time(now)}',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Row(
            children: [
              SizedBox(
                width: _timeWidth,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '지금',
                    style: AppType.text(12, weight: FontWeight.w800, color: AppColors.alert),
                  ),
                ),
              ),
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: AppColors.alert, shape: BoxShape.circle),
              ),
              const Expanded(
                child: ColoredBox(color: AppColors.alert, child: SizedBox(height: 2)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    child: Text(text, style: AppType.text(13, color: AppColors.inkMuted)),
  );
}

class _AddRow extends StatelessWidget {
  const _AddRow({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '할 일 추가',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: 12 + _timeWidth),
                const Icon(Icons.add_rounded, size: 20, color: AppColors.ink),
                const SizedBox(width: 6),
                Text('할 일 추가', style: AppType.text(14, weight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
