import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/planner_controller.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../domain/dates.dart';

/// 오늘 할 일을 추가하는 아래쪽 시트.
Future<void> showAddTaskSheet(
  BuildContext context,
  PlannerController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.background,
    // 길게 미끄러지듯 올라오고, 닫을 땐 빠르게 내려가요.
    sheetAnimationStyle: AnimationStyle(
      duration: Motion.of(context, const Duration(milliseconds: 460)),
      reverseDuration: Motion.of(context, const Duration(milliseconds: 260)),
      curve: Motion.emphasized,
      reverseCurve: Curves.easeIn,
    ),
    builder: (context) {
      SheetDepth.attach(context);
      return _AddTaskSheet(controller: controller);
    },
  );
}

class _AddTaskSheet extends StatefulWidget {
  const _AddTaskSheet({required this.controller});

  final PlannerController controller;

  @override
  State<_AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<_AddTaskSheet> {
  final title = TextEditingController();
  late String subjectId = widget.controller.subjects.first.id;
  late int startMinute = _nextHalfHour(widget.controller.now);
  int duration = 60;
  bool saving = false;

  static int _nextHalfHour(DateTime now) {
    final m = now.hour * 60 + now.minute;
    return ((m ~/ 30) + 1) * 30 % (24 * 60);
  }

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: startMinute ~/ 60, minute: startMinute % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => startMinute = picked.hour * 60 + picked.minute);
    }
  }

  Future<void> save() async {
    final text = title.text.trim();
    if (text.isEmpty || saving) return;
    setState(() => saving = true);
    HapticFeedback.mediumImpact();
    await widget.controller.addTask(
      subjectId: subjectId,
      title: text,
      startMinute: startMinute,
      durationMinutes: duration,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final label = AppText.body(size: 13, weight: FontWeight.w700);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '할 일 추가',
            style: AppText.body(size: 19, weight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: title,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => save(),
            style: AppText.body(size: 15),
            decoration: InputDecoration(
              labelText: '할 일',
              hintText: '예: 행정법 기출 3회독',
              filled: true,
              fillColor: AppColors.tile,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('과목', style: label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in widget.controller.subjects)
                ChoiceChip(
                  label: Text(s.name),
                  selected: s.id == subjectId,
                  showCheckmark: false,
                  selectedColor: s.color,
                  labelStyle: AppText.body(
                    size: 14,
                    weight: FontWeight.w700,
                    color: s.id == subjectId ? Colors.white : AppColors.text,
                  ),
                  onSelected: (_) => setState(() => subjectId = s.id),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('시작', style: label),
              const Spacer(),
              TextButton.icon(
                onPressed: pickTime,
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(hhmm(startMinute), style: AppText.number(size: 16)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('길이', style: label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final m in const [30, 60, 90, 120])
                ChoiceChip(
                  label: Text('$m분'),
                  selected: m == duration,
                  showCheckmark: false,
                  selectedColor: AppColors.strong,
                  labelStyle: AppText.body(
                    size: 14,
                    weight: FontWeight.w700,
                    color: m == duration ? Colors.white : AppColors.text,
                  ),
                  onSelected: (_) => setState(() => duration = m),
                ),
            ],
          ),
          const SizedBox(height: 20),
          ValueListenableBuilder(
            valueListenable: title,
            builder: (context, value, _) => FilledButton(
              onPressed: value.text.trim().isEmpty || saving ? null : save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.strong,
                minimumSize: const Size.fromHeight(52),
              ),
              child: Text(
                '추가',
                style: AppText.body(
                  size: 15,
                  weight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
