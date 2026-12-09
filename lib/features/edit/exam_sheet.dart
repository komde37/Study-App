import 'package:material_ui/material_ui.dart';

import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 다가오는 날(디데이) 정하기: 발표, 여행, 시험, 마감처럼 손꼽아 기다리는 날 하나. 정하지 않아도 돼요.
/// 저장하면 [Saved], 지우면 [Deleted], 그냥 닫으면 null이에요.
Future<SheetResult<ExamInfo>?> showExamSheet(BuildContext context, {ExamInfo? initial, required DateTime today}) {
  return showAppSheet<SheetResult<ExamInfo>>(
    context,
    title: '다가오는 날',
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
      initialDate: _date != null && !_date!.isBefore(today) ? _date! : DateTime(today.year, today.month + 1, today.day),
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
        AppTextField(controller: _name, hint: '예: 발표, 제주 여행, 자격증 시험', maxLength: 40),
        const FieldLabel('날짜'),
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
          onPressed: date == null
              ? null
              : () => Navigator.pop(context, Saved(ExamInfo(name: _name.text.trim(), date: date))),
        ),
        if (widget.initial != null) ...[
          const SizedBox(height: 10),
          AppButton(
            label: '다가오는 날 지우기',
            danger: true,
            onPressed: () => Navigator.pop(context, const Deleted<ExamInfo>()),
          ),
        ],
      ],
    );
  }
}
