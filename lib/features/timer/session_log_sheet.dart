import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';

/// 오늘 잰 기록(끝난 것만), 최근 것부터. 어제 밤에 시작해서 자정을 넘겨 끝난 기록도 넣어요.
List<StudySession> todaySessionsOf(HomeController c) {
  final today = c.data.today;
  return [
    for (final s in c.studyState.sessions)
      if (!s.running && s.end!.isAfter(today)) s,
  ]..sort((a, b) => b.start.compareTo(a.start));
}

/// 타이머 탭 "오늘 기록"을 눌렀을 때. 잘못 잰 기록을 지울 수 있어요(두 번 눌러야 지워요).
Future<void> showSessionLogSheet(BuildContext context, HomeController c) => showAppSheet<void>(
  context,
  title: '오늘 기록',
  builder: (_) => _SessionLog(controller: c),
);

class _SessionLog extends StatefulWidget {
  const _SessionLog({required this.controller});
  final HomeController controller;

  @override
  State<_SessionLog> createState() => _SessionLogState();
}

class _SessionLogState extends State<_SessionLog> {
  /// 한 번 눌러서 지울지 묻는 중인 기록.
  int? _confirm;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final sessions = todaySessionsOf(c);
        if (sessions.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              '오늘 잰 기록이 없어요.',
              textAlign: TextAlign.center,
              style: AppType.text(14, color: AppColors.inkMuted),
            ),
          );
        }
        // 합계는 오늘 몫만 세요(자정 앞부분은 어제 집중이라서). 타이머 화면의 "오늘 집중"과 맞아요.
        final today = c.data.today;
        final tomorrow = DateTime(today.year, today.month, today.day + 1);
        final total = sessions.fold<double>(0, (sum, s) => sum + s.minutesWithin(today, tomorrow, s.end!));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('합계 ${Fmt.duration(total)} · 잘못 잰 기록은 지울 수 있어요.', style: AppType.text(14, color: AppColors.inkMuted)),
            const SizedBox(height: 12),
            for (final s in sessions) ...[
              _SessionRow(
                session: s,
                today: today,
                subject: c.data.subjectOrNull(s.subjectId),
                confirming: _confirm == s.id,
                onDelete: () async {
                  if (_confirm != s.id) {
                    setState(() => _confirm = s.id);
                    return;
                  }
                  setState(() => _confirm = null);
                  await c.deleteSession(s.id);
                },
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.session,
    required this.today,
    required this.subject,
    required this.confirming,
    required this.onDelete,
  });

  final StudySession session;
  final DateTime today;
  final Subject? subject;
  final bool confirming;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final end = session.end!;
    final minutes = session.minutesWithin(session.start, end, end);
    final name = session.subjectId == null ? '분류 없음' : (subject?.name ?? '지운 분류');
    // 어제 시작한 기록은 "어제 23:10–01:20"처럼 날을 붙여요.
    final from = session.start.isBefore(today) ? '${Fmt.dayName(session.start, today)} ' : '';
    final span = '$from${Fmt.time(session.start)}–${Fmt.time(end)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(color: AppColors.tile, borderRadius: BorderRadius.circular(AppRadius.smallTile)),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: subject?.palette.main ?? AppColors.inkFaint, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              container: true,
              label: '$name, $span, ${Fmt.duration(minutes)}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: AppType.text(14, weight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text('$span · ${Fmt.duration(minutes)}', style: AppType.text(13, color: AppColors.inkMuted)),
                ],
              ),
            ),
          ),
          if (confirming)
            TextButton(
              onPressed: onDelete,
              style: TextButton.styleFrom(foregroundColor: AppColors.alert),
              child: Text(
                '한 번 더 누르면 지워요',
                style: AppType.text(13, weight: FontWeight.w700, color: AppColors.alert),
              ),
            )
          else
            IconButton(
              tooltip: '$name $from${Fmt.time(session.start)} 기록 지우기',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.inkMuted),
            ),
        ],
      ),
    );
  }
}
