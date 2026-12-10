import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../../domain/replan.dart';
import '../edit/capture_sheet.dart';
import '../edit/note_sheet.dart';
import '../edit/review_sheet.dart';
import '../home/home_state.dart';
import '../home/widgets/app_tab_bar.dart';

/// 홈과 캘린더 탭이 같이 쓰는 하루 동작: 미루기, 다시 배치, 빠르게 적기, 기록 고치기, 회고.

/// 화면 아래, 떠 있는 탭 바 위에 잠깐 뜨는 알림. [undo]가 있으면 "되돌리기" 버튼이 붙어요.
void showNotice(BuildContext context, String message, {VoidCallback? undo}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: AppType.text(14, weight: FontWeight.w600, color: AppColors.onStrong),
        ),
        backgroundColor: AppColors.strong,
        behavior: SnackBarBehavior.floating,
        // 탭 바를 가리지 않게 그 위에 띄워요(알림이 떠 있는 동안에도 탭을 바꿀 수 있어요).
        margin: const EdgeInsets.fromLTRB(16, 0, 16, AppTabBar.height + 16),
        duration: const Duration(seconds: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.smallTile)),
        action: undo == null ? null : SnackBarAction(label: '되돌리기', textColor: AppColors.onStrong, onPressed: undo),
      ),
    );
}

/// 옮긴 자리를 짧게: "내일 16:00", "목 · 시간 없이".
String moveLabel(TaskMove m, DateTime today) {
  final day = Fmt.dayName(m.day, today);
  final name = day.contains('월 ') ? Fmt.weekdayShort(m.day) : day;
  final start = m.start;
  return start == null ? '$name · 시간 없이' : '$name ${Fmt.time(start)}';
}

/// "미루기": 30분 뒤 또는 다음 날 빈 시간(고정 약속을 피해요). 고른 대로 옮기고 알림을 띄워요.
Future<void> postponeMenu(BuildContext context, HomeController c, StudyTask task) async {
  final start = task.start;
  final preview = c.previewPostpone(task.id);
  if (preview == null) return;
  final today = c.data.today;
  final later = start?.add(const Duration(minutes: 30));
  final canLater = later != null && later.day == start!.day;
  final picked = await showActionSheet(
    context,
    title: '${task.title} 미루기',
    actions: [
      if (canLater) SheetAction('30분 뒤 · ${Fmt.time(later)}', icon: Icons.schedule_rounded),
      SheetAction('다음 날 빈 시간 · ${moveLabel(preview, today)}', icon: Icons.event_available_rounded),
    ],
  );
  if (picked == null || !context.mounted) return;
  if (canLater && picked == 0) {
    await c.postponeTask(task.id);
    return;
  }
  final move = await c.postponeToNextDay(task.id);
  if (move == null || !context.mounted) return;
  // 알림은 시각이 있는 할 일에만 있어요. 시각이 없던 할 일이 시각 없이 옮겨 가면 바뀐 알림이 없어요.
  final reminder = start != null || move.start != null ? ' 알림도 바꿨어요.' : '';
  showNotice(context, '옮겼어요: ${moveLabel(move, today)}.$reminder', undo: () => c.undoMoves([move]));
}

/// 남은 일 다시 배치: 밀린 할 일을 지금 이후 빈 시간에. 되돌릴 수 있어요.
Future<void> replanNow(BuildContext context, HomeController c) async {
  final moves = await c.replanRemaining();
  if (moves.isEmpty || !context.mounted) return;
  final tomorrow = moves.where((m) => m.changesDay).length;
  final message = tomorrow == 0
      ? '${moves.length}개를 오늘 빈 시간에 다시 놓았어요'
      : '${moves.length - tomorrow}개는 오늘, $tomorrow개는 다음 날 빈 시간에 놓았어요';
  showNotice(context, message, undo: () => c.undoMoves(moves));
}

/// 빠르게 적기 창. [initialText]를 채워서 열 수 있어요(예: "이번 주 ").
Future<void> openCapture(BuildContext context, HomeController c, DateTime day, {String initialText = ''}) {
  return showCaptureSheet(
    context,
    subjects: c.data.subjects,
    day: day,
    now: c.data.now,
    initialText: initialText,
    onSave: (capture, kind, subjectId) => c.saveCapture(capture, kind: kind, subjectId: subjectId),
  );
}

/// 메모·생각·앱 일정 고치기.
Future<void> editNote(BuildContext context, HomeController c, Note note) async {
  final r = await showNoteSheet(context, note: note);
  switch (r) {
    case Saved(:final value):
      await c.updateNote(value);
    case Deleted():
      await c.deleteNote(note.id);
    case null:
      break;
  }
}

/// 시간표에서 앱 일정을 눌렀을 때.
Future<void> editAppEvent(BuildContext context, HomeController c, CalendarEvent e) async {
  final note = c.data.noteOfEvent(e);
  if (note != null) await editNote(context, c, note);
}

/// 하루 회고 창.
Future<void> openReview(BuildContext context, HomeController c, DateTime day) {
  final data = c.data;
  final tasks = data.tasksOn(day);
  final isToday = day == data.today;
  return showReviewSheet(
    context,
    title: '${Fmt.dayName(day, data.today)} 돌아보기',
    done: [
      for (final t in tasks)
        if (t.done) t,
    ],
    undone: [
      for (final t in tasks)
        if (!t.done) t,
    ],
    dropped: data.droppedOn(day),
    review: data.reviewOn(day)?.body ?? '',
    onPostponeUndone: () async {
      final moves = await c.postponeUndone(day);
      return (moved: moves.length, reminders: moves.any((m) => m.task.start != null || m.start != null));
    },
    decide: ReviewDecisions(
      moveOne: (t) async {
        final to = (await c.postponeToNextDay(t.id))?.moved;
        final toDay = to?.onDay;
        if (to == null || toDay == null) return null;
        final start = to.start;
        return start == null ? Fmt.weekday(toDay) : '${Fmt.weekday(toDay)} ${Fmt.time(start)}';
      },
      hold: (t) => c.holdTask(t.id),
      drop: (t) => c.dropTask(t.id),
      undoDrop: (t) => c.undoDrop(t.id),
    ),
    onSaveReview: (text) => c.setReview(day, text),
    studiedMinutes: isToday ? data.focusedMinutes : null,
    goalMinutes: isToday ? data.todayGoal : null,
  );
}

/// 주간 회고: [weekStart](월요일) 주의 한 일 · 못 한 일 · 제외한 일을 보고, 못 한 일은 하나씩
/// 다음 주로(날을 정하지 않은 다음 주 할 일) · 보류 · 제외 중에 정해요. 한 줄 회고는 그 주에 하나예요.
/// 지난주처럼 화면에 읽어 두지 않은 주도 열 수 있게 할 일을 새로 읽어요.
Future<void> openWeekReview(BuildContext context, HomeController c, DateTime weekStart) async {
  final all = await c.tasksOfWeek(weekStart);
  if (!context.mounted) return;
  final data = c.data;
  final thisWeek = DateTime(data.today.year, data.today.month, data.today.day - data.today.weekday + 1);
  final next = DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
  // 아직 오지 않은 날의 할 일은 못 한 일이 아니에요. 날을 정하지 않은 일은 이번 주 · 다음 주에서는 셈하고,
  // 지난 주에서는 빼요(못 한 것은 이미 이번 주 할 일로 넘어와 있어요. "지난주 못 한 일 N개"와도 같아요).
  final past = weekStart.isBefore(thisWeek);
  bool due(StudyTask t) => t.state == TaskState.week ? !past : !t.onDay!.isAfter(data.today);
  final done = [
    for (final t in all)
      if (t.done && t.state != TaskState.dropped) t,
  ];
  final undone = [
    for (final t in all)
      if (!t.done && t.state != TaskState.dropped && due(t)) t,
  ];
  final dropped = [
    for (final t in all)
      if (t.state == TaskState.dropped) t,
  ];
  final total = done.length + undone.length;
  final title = weekStart == thisWeek
      ? '이번 주 돌아보기'
      : weekStart == DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7)
      ? '지난주 돌아보기'
      : '${weekStart.month}월 ${weekStart.day}일 주 돌아보기';
  return showReviewSheet(
    context,
    title: title,
    period: ReviewPeriod.week,
    summary: total == 0 ? null : '할 일 $total개 중 ${done.length}개 완료',
    done: done,
    undone: undone,
    dropped: dropped,
    review: data.weekReviewOn(weekStart)?.body ?? '',
    onPostponeUndone: () async {
      // 이 창에서 아직 정하지 않은 못 한 일만 남아 있어요(정한 것은 상태가 바뀌었어요).
      final left = [
        for (final t in await c.tasksOfWeek(weekStart))
          if (!t.done && t.state != TaskState.dropped && due(t)) t,
      ];
      await c.moveToWeek(left, next);
      return (moved: left.length, reminders: left.any((t) => t.start != null));
    },
    decide: ReviewDecisions(
      moveOne: (t) async {
        await c.moveToWeek([t], next);
        return '다음 주 할 일';
      },
      hold: (t) => c.setTaskState(t, TaskState.held),
      drop: (t) => c.setTaskState(t, TaskState.dropped),
      // 이 창에서 제외한 것은 처음 모습 그대로, 전에 제외한 것은 진행 중으로 되돌려요.
      undoDrop: (t) => c.restoreTask(t.state == TaskState.dropped ? t.copyWith(state: TaskState.open) : t),
    ),
    onSaveReview: (text) => c.setWeekReview(weekStart, text),
  );
}

/// 회고를 보여 줄 때: 오늘 저녁(18시부터), 지난 날, 또는 이미 적은 날.
bool showsReview(HomeViewData data, DateTime day) =>
    day.isBefore(data.today) || (day == data.today && data.now.hour >= 18) || data.reviewOn(day) != null;

/// 얇은 한 줄 버튼(아이콘 + 글). "밀린 할 일 2개 · 빈 시간에 다시 놓기", "오늘 돌아보기".
class SlimAction extends StatelessWidget {
  const SlimAction({super.key, required this.icon, required this.label, required this.onTap, this.strong = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// 눈에 띄게(검은 바탕).
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final fg = strong ? AppColors.onStrong : AppColors.ink;
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.98,
        child: Material(
          color: strong ? AppColors.strong : AppColors.tile,
          shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(AppRadius.smallTile)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Icon(icon, size: 20, color: fg),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.text(14, weight: FontWeight.w700, color: fg),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 20, color: fg.withValues(alpha: 0.6)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 빠르게 적기 입력줄(누르면 창이 열려요). 홈과 캘린더 탭 날짜 줄 아래.
class CaptureBar extends StatelessWidget {
  const CaptureBar({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: '빠르게 적기, 할 일 · 일정 · 메모 · 생각',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: AppColors.tile,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.add_rounded, size: 20, color: AppColors.ink),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '빠르게 적기 · 할 일 · 일정 · 메모 · 생각',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.text(15, color: AppColors.inkMuted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
