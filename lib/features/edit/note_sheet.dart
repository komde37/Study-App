import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../design/widgets/sheet.dart';
import '../../design/widgets/time_wheel.dart';
import '../../domain/models.dart';

/// 빠른 기록(일정 · 메모 · 생각) 고치기. 일정이면 시작 시각과 길이도 고쳐요.
Future<SheetResult<Note>?> showNoteSheet(BuildContext context, {required Note note}) {
  return showAppSheet<SheetResult<Note>>(
    context,
    title: '${note.kind.label} 고치기',
    builder: (_) => _NoteForm(note: note),
  );
}

/// 일정 길이 칩(분).
const _lengths = [30, 60, 90, 120, 180];

class _NoteForm extends StatefulWidget {
  const _NoteForm({required this.note});
  final Note note;

  @override
  State<_NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends State<_NoteForm> {
  late final _body = TextEditingController(text: widget.note.body);
  late NoteKind _kind = widget.note.kind;
  late TimeOfDay? _time = widget.note.start == null ? null : TimeOfDay.fromDateTime(widget.note.start!);
  late int _minutes = switch ((widget.note.start, widget.note.end)) {
    (final s?, final e?) => e.difference(s).inMinutes,
    _ => 60,
  };

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  bool get _valid => _body.text.trim().isNotEmpty;

  void _save() {
    if (!_valid) return;
    final d = widget.note.day;
    final t = _time;
    final start = _kind == NoteKind.event && t != null ? DateTime(d.year, d.month, d.day, t.hour, t.minute) : null;
    Navigator.pop(
      context,
      Saved(
        Note(
          id: widget.note.id,
          day: d,
          kind: _kind,
          body: _body.text.trim(),
          start: start,
          end: start?.add(Duration(minutes: _minutes)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final time = _time;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _body,
          hint: '내용',
          maxLength: 200,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        const FieldLabel('종류'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in const [NoteKind.event, NoteKind.note, NoteKind.idea])
              PillChoice(label: '${k.mark} ${k.label}', selected: _kind == k, onTap: () => setState(() => _kind = k)),
          ],
        ),
        SmoothSize(
          alignment: Alignment.topCenter,
          child: _kind != NoteKind.event
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const FieldLabel('시간'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        PillChoice(label: '없음', selected: time == null, onTap: () => setState(() => _time = null)),
                        PillChoice(
                          label: '정하기',
                          selected: time != null,
                          onTap: () => setState(() => _time ??= const TimeOfDay(hour: 9, minute: 0)),
                        ),
                      ],
                    ),
                    if (time != null) ...[
                      const SizedBox(height: 10),
                      TimeWheel(value: time, onChanged: (t) => setState(() => _time = t)),
                      const FieldLabel('길이'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final m in _lengths)
                            PillChoice(
                              label: m < 60 ? '$m분' : (m % 60 == 0 ? '${m ~/ 60}시간' : '${m ~/ 60}시간 ${m % 60}분'),
                              selected: _minutes == m,
                              onTap: () => setState(() => _minutes = m),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 24),
        AppButton(label: '저장', onPressed: _valid ? _save : null),
        const SizedBox(height: 10),
        AppButton(label: '지우기', danger: true, onPressed: () => Navigator.pop(context, const Deleted<Note>())),
      ],
    );
  }
}
