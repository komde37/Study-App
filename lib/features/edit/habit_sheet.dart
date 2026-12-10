import 'package:material_ui/material_ui.dart';

import '../../design/widgets/sheet.dart';
import '../../domain/models.dart';

/// 습관 더하기 · 고치기. 이름만 적어요. [initial]이 있으면 고치기이고 지우기 버튼이 보여요.
Future<SheetResult<String>?> showHabitSheet(BuildContext context, {Note? initial}) {
  return showAppSheet<SheetResult<String>>(
    context,
    title: initial == null ? '습관 더하기' : '습관 고치기',
    builder: (_) => _HabitForm(initial: initial),
  );
}

class _HabitForm extends StatefulWidget {
  const _HabitForm({this.initial});
  final Note? initial;

  @override
  State<_HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends State<_HabitForm> {
  late final _name = TextEditingController(text: widget.initial?.body ?? '');

  /// 지우기는 한 날 기록까지 모두 지워서 두 번 눌러야 해요(분류 지우기와 같아요).
  bool _confirmDelete = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _valid => _name.text.trim().isNotEmpty;

  void _save() {
    if (!_valid) return;
    Navigator.pop(context, Saved(_name.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _name,
          hint: '예: 30분 걷기, 물 마시기, 일기',
          maxLength: 30,
          autofocus: widget.initial == null,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 24),
        AppButton(label: '저장', onPressed: _valid ? _save : null),
        if (widget.initial != null) ...[
          const SizedBox(height: 10),
          AppButton(
            label: _confirmDelete ? '한 날 기록도 모두 지워져요. 한 번 더 누르면 지워요' : '지우기(한 날 기록도 함께)',
            danger: true,
            onPressed: () {
              if (_confirmDelete) {
                Navigator.pop(context, const Deleted<String>());
              } else {
                setState(() => _confirmDelete = true);
              }
            },
          ),
        ],
      ],
    );
  }
}
