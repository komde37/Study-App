import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

enum LongTimerChoice { pickEnd, stopNow, keep }

/// 타이머가 [HomeController.longTimer] 넘게 돌고 있으면 깜빡한 건 아닌지 물어요.
///
/// 멈춘 시각을 고르면 그때까지만 기록하고, 계속 재기(또는 그냥 닫기)면 3시간 뒤에 다시 물어요.
Future<void> askAboutLongTimer(BuildContext context, HomeController c) async {
  final r = c.longRunningTimer;
  if (r == null) return;
  final subject = c.data.subjectOrNull(r.subjectId);
  final choice = await showAppSheet<LongTimerChoice>(
    context,
    title: '타이머가 오래 켜져 있어요',
    builder: (_) => _LongTimerForm(session: r, subjectName: subject?.name, now: c.clock()),
  );
  switch (choice) {
    case LongTimerChoice.stopNow:
      await c.stopTimer();
    case LongTimerChoice.pickEnd:
      if (!context.mounted) return;
      final picked = await showTimePicker(
        context: context,
        helpText: '멈춘 시각',
        initialTime: TimeOfDay.fromDateTime(r.start.add(const Duration(hours: 1))),
      );
      if (picked == null) return c.keepTimer();
      await c.stopTimerAt(timerEndFrom(picked, start: r.start, now: c.clock()));
    case LongTimerChoice.keep || null:
      await c.keepTimer();
  }
}

/// 시계에서 고른 시각을 타이머 시작 뒤 처음 오는 그 시각으로 바꿔요(자정을 넘겨 재던 것도 맞게).
/// 지금보다 뒤면 지금으로 맞춰요.
DateTime timerEndFrom(TimeOfDay t, {required DateTime start, required DateTime now}) {
  var end = DateTime(start.year, start.month, start.day, t.hour, t.minute);
  if (!end.isAfter(start)) end = DateTime(start.year, start.month, start.day + 1, t.hour, t.minute);
  return end.isAfter(now) ? now : end;
}

class _LongTimerForm extends StatelessWidget {
  const _LongTimerForm({required this.session, required this.subjectName, required this.now});

  final StudySession session;
  final String? subjectName;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final minutes = now.difference(session.start).inMinutes.toDouble();
    final what = subjectName == null ? '' : '$subjectName, ';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$what${Fmt.when(session.start, DateTime(now.year, now.month, now.day))}부터 ${Fmt.duration(minutes)}째 재고 있어요.',
          style: AppType.text(17, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          '깜빡하고 안 껐다면 멈춘 시각을 골라 주세요. 그때까지만 집중한 걸로 기록해요.',
          style: AppType.text(14, color: AppColors.inkMuted).copyWith(height: 1.45),
        ),
        const SizedBox(height: 20),
        AppButton(label: '멈춘 시각 고르기', onPressed: () => Navigator.pop(context, LongTimerChoice.pickEnd)),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: '지금 멈추기',
                quiet: true,
                onPressed: () => Navigator.pop(context, LongTimerChoice.stopNow),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                label: '계속 재기',
                quiet: true,
                onPressed: () => Navigator.pop(context, LongTimerChoice.keep),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
