import 'package:material_ui/material_ui.dart';

import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 할 일 편집 창이 돌려주는 값.
class TaskDraft {
  const TaskDraft({required this.title, required this.subjectId, this.time});
  final String title;
  final String subjectId;

  /// 시작 시각. null이면 시간 없이.
  final TimeOfDay? time;
}

/// 할 일 추가·고치기. [initial]이 있으면 고치기이고 지우기 버튼이 보여요.
Future<SheetResult<TaskDraft>?> showTaskSheet(
  BuildContext context, {
  required List<Subject> subjects,
  StudyTask? initial,
  String? subjectId,
}) {
  return showAppSheet<SheetResult<TaskDraft>>(
    context,
    title: initial == null ? '할 일 추가' : '할 일 고치기',
    builder: (_) => _TaskForm(subjects: subjects, initial: initial, subjectId: subjectId),
  );
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({required this.subjects, this.initial, this.subjectId});
  final List<Subject> subjects;
  final StudyTask? initial;
  final String? subjectId;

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

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  bool get _valid => _title.text.trim().isNotEmpty && _subjectId != null;

  void _save() {
    if (!_valid) return;
    Navigator.pop(context, Saved(TaskDraft(title: _title.text.trim(), subjectId: _subjectId!, time: _time)));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time ?? TimeOfDay.now());
    if (picked != null) setState(() => _time = picked);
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
            PillChoice(label: '시간 없이', selected: time == null, onTap: () => setState(() => _time = null)),
            PillChoice(
              label: time == null ? '시간 정하기' : Fmt.time(DateTime(2000, 1, 1, time.hour, time.minute)),
              icon: Icons.schedule_rounded,
              selected: time != null,
              onTap: _pickTime,
            ),
          ],
        ),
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
