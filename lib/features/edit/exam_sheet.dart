import 'package:material_ui/material_ui.dart';

import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 시험 이름과 날짜 정하기.
Future<ExamInfo?> showExamSheet(BuildContext context, {ExamInfo? initial, required DateTime today}) {
  return showAppSheet<ExamInfo>(
    context,
    title: '시험 정하기',
    builder: (_) => _ExamForm(initial: initial, today: today),
  );
}

class _ExamForm extends StatefulWidget {
  const _ExamForm({this.initial, required this.today});
  final ExamInfo? initial;
  final DateTime today;

  @override
  State<_ExamForm> createState() => _ExamFormState();
}

class _ExamFormState extends State<_ExamForm> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late DateTime? _date = widget.initial?.date;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateTime(widget.today.year, widget.today.month, widget.today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date != null && !_date!.isBefore(today) ? _date! : DateTime(today.year, today.month + 3, today.day),
      firstDate: today,
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final date = _date;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(controller: _name, hint: '예: 9급 공무원 일반행정', maxLength: 40),
        const FieldLabel('시험 날짜'),
        Wrap(
          children: [
            PillChoice(
              label: date == null ? '날짜 고르기' : '${Fmt.dateLong(date)}  ${Fmt.dday(widget.today, date)}',
              icon: Icons.event_rounded,
              selected: date != null,
              onTap: _pickDate,
            ),
          ],
        ),
        const SizedBox(height: 24),
        AppButton(
          label: '저장',
          onPressed: date == null ? null : () => Navigator.pop(context, ExamInfo(name: _name.text.trim(), date: date)),
        ),
      ],
    );
  }
}
