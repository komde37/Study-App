import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 할 일 편집 창이 돌려주는 값.
class TaskDraft {
  const TaskDraft({required this.title, required this.subjectId, this.time, this.link});
  final String title;
  final String subjectId;

  /// 시작 시각. null이면 시간 없이.
  final TimeOfDay? time;

  /// 붙인 캘린더 일정. 시각이 없으면 무시해요.
  final EventLink? link;
}

/// 할 일 추가·고치기. [initial]이 있으면 고치기이고 지우기 버튼이 보여요.
Future<SheetResult<TaskDraft>?> showTaskSheet(
  BuildContext context, {
  required List<Subject> subjects,
  StudyTask? initial,
  String? subjectId,
  List<CalendarEvent> events = const [],
}) {
  return showAppSheet<SheetResult<TaskDraft>>(
    context,
    title: initial == null ? '할 일 추가' : '할 일 고치기',
    builder: (_) => _TaskForm(subjects: subjects, initial: initial, subjectId: subjectId, events: events),
  );
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({required this.subjects, this.initial, this.subjectId, this.events = const []});
  final List<Subject> subjects;
  final StudyTask? initial;
  final String? subjectId;

  /// 그날 붙일 수 있는 캘린더 일정.
  final List<CalendarEvent> events;

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late String? _subjectId = widget.initial?.subjectId ?? widget.subjectId ?? widget.subjects.firstOrNull?.id;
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

  bool get _valid => _title.text.trim().isNotEmpty && _subjectId != null;

  void _save() {
    if (!_valid) return;
    Navigator.pop(
      context,
      Saved(
        TaskDraft(title: _title.text.trim(), subjectId: _subjectId!, time: _time, link: _time == null ? null : _link),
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

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time ?? TimeOfDay.now());
    if (picked != null) setState(() => _time = picked);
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
          hint: '예: 기출 2회독',
          autofocus: widget.initial == null,
          maxLength: 60,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        const FieldLabel('과목'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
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
        const FieldLabel('시간'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PillChoice(
              label: '시간 없이',
              selected: time == null,
              onTap: () => setState(() {
                _time = null;
                _link = null;
              }),
            ),
            PillChoice(
              label: time == null ? '시간 정하기' : Fmt.time(DateTime(2000, 1, 1, time.hour, time.minute)),
              icon: Icons.schedule_rounded,
              selected: time != null,
              onTap: _pickTime,
            ),
          ],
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
