import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 하루 회고: 한 일 · 못 한 일 · 한 줄 회고. 못 한 일은 버튼 하나로 다음 날 빈 시간에 옮겨요.
///
/// 완료 체크만으로는 남지 않는 "왜 못 했는지, 내일은 어떻게"를 한 줄로 적어 둬요.
Future<void> showReviewSheet(
  BuildContext context, {
  required String title,
  required List<StudyTask> done,
  required List<StudyTask> undone,
  required String review,
  required Future<({int moved, bool reminders})> Function() onPostponeUndone,
  required Future<void> Function(String text) onSaveReview,
  int? studiedMinutes,
  int? goalMinutes,
}) {
  return showAppSheet<void>(
    context,
    title: title,
    builder: (_) => _ReviewForm(
      done: done,
      undone: undone,
      review: review,
      onPostponeUndone: onPostponeUndone,
      onSaveReview: onSaveReview,
      studiedMinutes: studiedMinutes,
      goalMinutes: goalMinutes,
    ),
  );
}

class _ReviewForm extends StatefulWidget {
  const _ReviewForm({
    required this.done,
    required this.undone,
    required this.review,
    required this.onPostponeUndone,
    required this.onSaveReview,
    this.studiedMinutes,
    this.goalMinutes,
  });

  final List<StudyTask> done;
  final List<StudyTask> undone;
  final String review;

  /// 옮긴 개수와, 알림이 바뀌었는지(시각이 있던 할 일이나 시각을 받은 할 일이 있었는지).
  final Future<({int moved, bool reminders})> Function() onPostponeUndone;
  final Future<void> Function(String text) onSaveReview;
  final int? studiedMinutes;
  final int? goalMinutes;

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  late final _text = TextEditingController(text: widget.review);
  ({int moved, bool reminders})? _moved;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _postpone() async {
    setState(() => _busy = true);
    try {
      final r = await widget.onPostponeUndone();
      if (mounted) setState(() => _moved = r);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    await widget.onSaveReview(_text.text);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final studied = widget.studiedMinutes;
    final goal = widget.goalMinutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 타이머를 쓴 날만: 집중한 시간(목표를 정했으면 목표와 함께).
        if (studied != null && (studied > 0 || (goal ?? 0) > 0))
          Text(
            (goal ?? 0) > 0
                ? '집중 ${Fmt.hoursMinutes(studied.toDouble())} / 목표 ${Fmt.hoursMinutes(goal!.toDouble())}'
                : '집중 ${Fmt.hoursMinutes(studied.toDouble())}',
            style: AppType.text(15, weight: FontWeight.w700),
          ),
        _Section(
          title: '한 일 ${widget.done.length}',
          empty: '아직 완료한 할 일이 없어요',
          children: [for (final t in widget.done) _Line(mark: '✓', task: t, faint: true)],
        ),
        _Section(
          title: '못 한 일 ${widget.undone.length}',
          empty: '다 했어요',
          children: [for (final t in widget.undone) _Line(mark: '•', task: t)],
        ),
        if (widget.undone.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: SmoothSize(
              alignment: Alignment.topCenter,
              child: _moved == null
                  ? AppButton(label: '못 한 일 모두 다음 날 빈 시간으로', quiet: true, onPressed: _busy ? null : _postpone)
                  : Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          '${_moved!.moved}개를 다음 날로 옮겼어요.${_moved!.reminders ? ' 알림도 바꿨어요.' : ''}',
                          style: AppType.text(14, weight: FontWeight.w700),
                        ),
                      ),
                    ),
            ),
          ),
        const FieldLabel('한 줄 회고'),
        AppTextField(
          controller: _text,
          hint: '예: 오후 회의가 길어져 보고서를 못 함, 내일은 아침에',
          maxLength: 200,
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 20),
        AppButton(label: '저장', onPressed: _save),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.empty, required this.children});
  final String title;
  final String empty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(title),
        if (children.isEmpty) Text(empty, style: AppType.text(14, color: AppColors.inkMuted)) else ...children,
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.mark, required this.task, this.faint = false});
  final String mark;
  final StudyTask task;
  final bool faint;

  @override
  Widget build(BuildContext context) {
    final from = task.movedFrom;
    final day = task.onDay;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Text(
              mark,
              style: AppType.text(15, weight: FontWeight.w800, color: AppColors.inkMuted),
            ),
          ),
          Expanded(
            child: Text(
              [task.title, if (from != null && day != null) Fmt.moved(from, day)].join('  ·  '),
              style: AppType.text(15, color: faint ? AppColors.inkMuted : AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
