import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 처음 열었을 때: 시험 이름과 날짜, 공부할 과목을 정해요. 날짜는 나중에 정해도 돼요.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.today, required this.onDone});

  final DateTime today;
  final Future<void> Function({ExamInfo? exam, required List<String> subjectNames}) onDone;

  /// 고르기 쉬운 과목 이름. 없는 과목은 직접 적어요.
  static const suggestions = ['국어', '영어', '한국사', '수학', '행정법', '행정학', '사회', '과학'];

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _exam = TextEditingController();
  final _custom = TextEditingController();
  DateTime? _date;
  final _subjects = <String>[];
  bool _saving = false;

  @override
  void dispose() {
    _exam.dispose();
    _custom.dispose();
    super.dispose();
  }

  void _toggle(String name) => setState(() => _subjects.contains(name) ? _subjects.remove(name) : _subjects.add(name));

  void _addCustom() {
    final name = _custom.text.trim();
    if (name.isEmpty) return;
    setState(() {
      if (!_subjects.contains(name)) _subjects.add(name);
      _custom.clear();
    });
  }

  Future<void> _pickDate() async {
    final t = DateTime(widget.today.year, widget.today.month, widget.today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime(t.year, t.month + 3, t.day),
      firstDate: t,
      lastDate: DateTime(t.year + 5, 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _done() async {
    setState(() => _saving = true);
    final date = _date;
    await widget.onDone(
      exam: date == null ? null : ExamInfo(name: _exam.text.trim(), date: date),
      subjectNames: List.of(_subjects),
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final date = _date;
    final custom = [
      for (final s in _subjects)
        if (!SetupScreen.suggestions.contains(s)) s,
    ];
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.screenX, 28, AppSpace.screenX, 24),
          children: [
            Text('시험 준비를\n시작해요', style: AppType.text(30, weight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('나중에 홈에서 언제든 바꿀 수 있어요.', style: AppType.text(14, color: AppColors.inkMuted)),
            const FieldLabel('어떤 시험이에요?'),
            AppTextField(controller: _exam, hint: '예: 9급 공무원 일반행정', maxLength: 40),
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
            const FieldLabel('공부할 과목'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in [...SetupScreen.suggestions, ...custom])
                  () {
                    final i = _subjects.indexOf(name);
                    final palette = SubjectPalettes.all[(i < 0 ? 0 : i) % SubjectPalettes.all.length];
                    return PillChoice(
                      label: name,
                      selected: i >= 0,
                      color: i >= 0 ? palette.main : AppColors.ink,
                      onTap: () => _toggle(name),
                    );
                  }(),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    controller: _custom,
                    hint: '다른 과목 이름',
                    maxLength: 20,
                    onSubmitted: (_) => _addCustom(),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: AppColors.strong,
                  borderRadius: BorderRadius.circular(AppRadius.smallTile),
                  child: IconButton(
                    tooltip: '과목 넣기',
                    onPressed: _addCustom,
                    icon: const Icon(Icons.add_rounded, color: AppColors.onStrong),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),
            AppButton(
              label: _subjects.isEmpty ? '과목을 하나 이상 골라요' : '시작하기',
              onPressed: _subjects.isEmpty || _saving ? null : _done,
            ),
          ],
        ),
      ),
    );
  }
}
