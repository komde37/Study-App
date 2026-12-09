import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

class SubjectDraft {
  const SubjectDraft({required this.name, required this.paletteIndex, required this.dailyGoalMinutes});
  final String name;
  final int paletteIndex;
  final int dailyGoalMinutes;
}

/// 하루 집중 목표는 30분 단위로 0분(목표 없음)~10시간. 고를 때만 정해요.
const goalStep = 30;
const maxGoalMinutes = 600;

/// 분류(업무 · 개인 · 운동 · 공부처럼 할 일을 묶는 이름과 색) 추가 · 고치기.
/// 지워도 할 일은 "분류 없음"으로 남아요. 그래도 실수로 지우지 않게 두 번 눌러요.
Future<SheetResult<SubjectDraft>?> showSubjectSheet(BuildContext context, {Subject? initial, int nextPalette = 0}) {
  return showAppSheet<SheetResult<SubjectDraft>>(
    context,
    title: initial == null ? '분류 추가' : '분류 고치기',
    builder: (_) => _SubjectForm(initial: initial, nextPalette: nextPalette),
  );
}

class _SubjectForm extends StatefulWidget {
  const _SubjectForm({this.initial, required this.nextPalette});
  final Subject? initial;
  final int nextPalette;

  @override
  State<_SubjectForm> createState() => _SubjectFormState();
}

class _SubjectFormState extends State<_SubjectForm> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late int _palette = (widget.initial?.paletteIndex ?? widget.nextPalette) % SubjectPalettes.all.length;
  late int _goal = widget.initial?.dailyGoalMinutes ?? 0;
  bool _confirmDelete = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _valid => _name.text.trim().isNotEmpty;

  void _save() {
    if (!_valid) return;
    Navigator.pop(
      context,
      Saved(SubjectDraft(name: _name.text.trim(), paletteIndex: _palette, dailyGoalMinutes: _goal)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _name,
          hint: '예: 업무, 개인, 운동',
          autofocus: widget.initial == null,
          maxLength: 20,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
        ),
        const FieldLabel('색'),
        Row(
          children: [
            for (var i = 0; i < SubjectPalettes.all.length; i++) ...[
              _Swatch(
                palette: SubjectPalettes.all[i],
                selected: i == _palette,
                onTap: () => setState(() => _palette = i),
              ),
              const SizedBox(width: 12),
            ],
          ],
        ),
        const FieldLabel('하루 집중 목표 (정하지 않아도 돼요)'),
        Row(
          children: [
            _RoundButton(
              icon: Icons.remove_rounded,
              label: '목표 줄이기',
              onTap: _goal > 0 ? () => setState(() => _goal -= goalStep) : null,
            ),
            Expanded(
              child: Text(
                _goal == 0 ? '목표 없음' : Fmt.duration(_goal.toDouble()),
                textAlign: TextAlign.center,
                style: AppType.text(22, weight: FontWeight.w800),
              ),
            ),
            _RoundButton(
              icon: Icons.add_rounded,
              label: '목표 늘리기',
              onTap: _goal < maxGoalMinutes ? () => setState(() => _goal += goalStep) : null,
            ),
          ],
        ),
        const SizedBox(height: 24),
        AppButton(label: '저장', onPressed: _valid ? _save : null),
        if (widget.initial != null) ...[
          const SizedBox(height: 10),
          AppButton(
            label: _confirmDelete ? '할 일은 "분류 없음"으로 남아요. 한 번 더 누르면 지워요' : '분류 지우기',
            danger: true,
            onPressed: () {
              if (_confirmDelete) {
                Navigator.pop(context, const Deleted<SubjectDraft>());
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

class _Swatch extends StatelessWidget {
  const _Swatch({required this.palette, required this.selected, required this.onTap});
  final SubjectPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '분류 색',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: palette.main,
            shape: BoxShape.circle,
            border: Border.all(color: selected ? AppColors.background : palette.main, width: 3),
            boxShadow: selected ? [BoxShadow(color: palette.main, spreadRadius: 2)] : null,
          ),
          child: selected ? const Icon(Icons.check_rounded, color: AppColors.onStrong, size: 20) : null,
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.tile,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: label,
        onPressed: onTap,
        icon: Icon(icon, color: onTap == null ? AppColors.inkFaint : AppColors.ink),
      ),
    );
  }
}
