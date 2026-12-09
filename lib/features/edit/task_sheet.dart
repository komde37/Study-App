import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../design/widgets/time_wheel.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 할 일 편집 창이 돌려주는 값.
class TaskDraft {
  const TaskDraft({required this.title, this.subjectId, this.time, this.link});
  final String title;

  /// 분류. 고르지 않았으면 null이에요.
  final String? subjectId;

  /// 시작 시각. null이면 시간 없이.
  final TimeOfDay? time;

  /// 붙인 캘린더 일정. 시각이 없으면 무시해요.
  final EventLink? link;
}

/// 할 일 추가·고치기. [initial]이 있으면 고치기이고 지우기 버튼이 보여요.
///
/// [day]가 오늘([now]의 날)이면 시간 칩이 "지금 · +30분 · +1시간"이고, 다른 날이면 "9시 · 14시 · 19시"예요.
/// [timeNote]는 시간 칩 아래 안내 줄이에요(예: 이번 주 할 일에 시각을 정하면 어느 날 일이 되는지).
Future<SheetResult<TaskDraft>?> showTaskSheet(
  BuildContext context, {
  required List<Subject> subjects,
  StudyTask? initial,
  String? subjectId,
  List<CalendarEvent> events = const [],
  DateTime? day,
  DateTime? now,
  String? timeNote,
}) {
  return showAppSheet<SheetResult<TaskDraft>>(
    context,
    title: initial == null ? '할 일 추가' : '할 일 고치기',
    builder: (_) => _TaskForm(
      subjects: subjects,
      initial: initial,
      subjectId: subjectId,
      events: events,
      quickTimes: quickTimes(day: day, now: now ?? DateTime.now()),
      timeNote: timeNote,
    ),
  );
}

/// 시간 칩: (이름, 시각). 오늘이면 지금부터 5분 단위로 올린 시각, 다른 날이면 아침·오후·저녁.
List<(String, TimeOfDay)> quickTimes({DateTime? day, required DateTime now}) {
  final today = DateTime(now.year, now.month, now.day);
  if (day == null || day == today) {
    // 5분 단위로 올려요(9:33 → 9:35). 자정을 넘으면 그 칩은 빼요.
    final start = now.add(Duration(minutes: (5 - now.minute % 5) % 5));
    final chips = [
      for (final (name, add) in [('지금', 0), ('+30분', 30), ('+1시간', 60)])
        if (start.add(Duration(minutes: add)).day == now.day)
          (name, TimeOfDay.fromDateTime(start.add(Duration(minutes: add)))),
    ];
    // 23:56처럼 5분 올리면 자정을 넘는 때도 "지금"은 남겨요.
    return chips.isEmpty ? [('지금', TimeOfDay.fromDateTime(now))] : chips;
  }
  return const [
    ('9시', TimeOfDay(hour: 9, minute: 0)),
    ('14시', TimeOfDay(hour: 14, minute: 0)),
    ('19시', TimeOfDay(hour: 19, minute: 0)),
  ];
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({
    required this.subjects,
    this.initial,
    this.subjectId,
    this.events = const [],
    this.quickTimes = const [],
    this.timeNote,
  });
  final List<Subject> subjects;
  final StudyTask? initial;
  final String? subjectId;
  final List<(String, TimeOfDay)> quickTimes;
  final String? timeNote;

  /// 그날 붙일 수 있는 캘린더 일정.
  final List<CalendarEvent> events;

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  late final _title = TextEditingController(text: widget.initial?.title ?? '');

  /// 고친다면 그 할 일의 분류, 새로 적는다면 보고 있던 분류(없으면 분류 없음).
  late String? _subjectId = widget.initial == null ? widget.subjectId : widget.initial!.subjectId;
  late TimeOfDay? _time = switch (widget.initial?.start) {
    final s? => TimeOfDay.fromDateTime(s),
    null => null,
  };
  late EventLink? _link = widget.initial?.link;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  bool get _valid => _title.text.trim().isNotEmpty;

  void _save() {
    if (!_valid) return;
    Navigator.pop(
      context,
      Saved(
        TaskDraft(title: _title.text.trim(), subjectId: _subjectId, time: _time, link: _time == null ? null : _link),
      ),
    );
  }

  void _toggleEvent(CalendarEvent e) => setState(() {
    if (_link?.eventId == e.id) {
      _link = null;
      return;
    }
    _link = EventLink.to(e);
    // 시각을 아직 안 정했으면 일정 시작 시각으로 맞춰요. 바꾸면 그 차이만큼 일정을 따라가요.
    _time ??= TimeOfDay.fromDateTime(e.start);
  });

  /// 칩으로 시각을 고르면 키보드를 내려서 아래 시간 바퀴가 보이게 해요.
  void _setTime(TimeOfDay t) {
    FocusScope.of(context).unfocus();
    setState(() => _time = t);
  }

  /// 그날 일정. 붙어 있던 일정이 목록에 없으면(옮겨졌거나 지난 일정) 그것도 보여 줘요.
  List<CalendarEvent> get _eventChoices {
    final link = _link ?? widget.initial?.link;
    return [
      if (link != null && !widget.events.any((e) => e.id == link.eventId))
        CalendarEvent(
          id: link.eventId,
          title: link.eventTitle,
          start: link.eventStart,
          end: link.eventStart.add(const Duration(hours: 1)),
        ),
      ...widget.events,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final time = _time;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _title,
          hint: '예: 보고서 초안, 장보기, 운동 30분',
          autofocus: widget.initial == null,
          maxLength: 60,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        // 분류는 만들어 둔 사람만 골라요. 고르지 않아도 돼요.
        if (widget.subjects.isNotEmpty) ...[
          const FieldLabel('분류 (고르지 않아도 돼요)'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PillChoice(label: '분류 없음', selected: _subjectId == null, onTap: () => setState(() => _subjectId = null)),
              for (final s in widget.subjects)
                PillChoice(
                  label: s.name,
                  selected: s.id == _subjectId,
                  color: s.palette.main,
                  tint: s.palette.tint,
                  onTap: () => setState(() => _subjectId = s.id),
                ),
            ],
          ),
        ],
        const FieldLabel('시간'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PillChoice(
              label: '없음',
              selected: time == null,
              onTap: () => setState(() {
                _time = null;
                _link = null;
              }),
            ),
            for (final (name, t) in widget.quickTimes)
              PillChoice(label: name, selected: time == t, onTap: () => _setTime(t)),
          ],
        ),
        if (widget.timeNote case final note?) ...[
          const SizedBox(height: 6),
          Text(note, style: AppType.text(13, color: AppColors.inkMuted)),
        ],
        // 칩을 누르면 바로 아래에 시·분 바퀴가 열려요. 칩에 없는 시각은 바퀴를 한 번씩 굴려 맞춰요.
        SmoothSize(
          alignment: Alignment.topCenter,
          child: time == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: TimeWheel(value: time, onChanged: (t) => setState(() => _time = t)),
                ),
        ),
        if (_eventChoices.isNotEmpty) ...[
          const FieldLabel('캘린더 일정에 붙이기'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _eventChoices)
                PillChoice(
                  // 시각을 앞에 둬서 이름이 길어 말줄임돼도 시각은 보여요.
                  label: '${Fmt.time(e.start)} ${e.title}',
                  icon: Icons.event_rounded,
                  selected: _link?.eventId == e.id,
                  onTap: () => _toggleEvent(e),
                ),
            ],
          ),
          if (_link != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('일정이 옮겨지면 이 할 일도 옮길지 물어봐요', style: AppType.text(13, color: AppColors.inkMuted)),
            ),
        ],
        const SizedBox(height: 24),
        AppButton(label: '저장', onPressed: _valid ? _save : null),
        if (widget.initial != null) ...[
          const SizedBox(height: 10),
          AppButton(label: '지우기', danger: true, onPressed: () => Navigator.pop(context, const Deleted<TaskDraft>())),
        ],
      ],
    );
  }
}
