import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../design/widgets/square_tile.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../edit/exam_sheet.dart';
import '../edit/subject_sheet.dart';
import '../edit/task_sheet.dart';
import 'home_state.dart';
import 'widgets/app_tab_bar.dart';
import 'widgets/big_tiles.dart';
import 'widgets/small_tiles.dart';
import 'widgets/week_strip.dart';

/// 홈. [controller]가 있으면 실제 앱이라 할 일·과목·시험·타이머를 고칠 수 있고,
/// 없으면 [data]만 그려요(테스트와 시안 비교용).
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.data,
    this.controller,
    this.onOpenTimer,
    this.onOpenHealth,
    this.onOpenChanges,
  });

  final HomeViewData data;
  final HomeController? controller;
  final VoidCallback? onOpenTimer;
  final VoidCallback? onOpenHealth;

  /// 머리의 "일정 변경" 알약을 눌렀을 때.
  final VoidCallback? onOpenChanges;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// 예시 데이터일 때만 화면 안에서 체크를 기억해요. 실제 앱은 데이터베이스에 저장해요.
  late List<StudyTask> _sampleTasks = widget.data.tasks;
  late int _selectedDay = widget.data.now.weekday - 1;
  String? _selectedSubject;

  HomeController? get _c => widget.controller;
  List<StudyTask> get _tasks => _c == null ? _sampleTasks : widget.data.tasks;

  DateTime get _weekStart {
    final now = widget.data.now;
    return DateTime(now.year, now.month, now.day - (now.weekday - 1));
  }

  DateTime get _selectedDate => DateTime(_weekStart.year, _weekStart.month, _weekStart.day + _selectedDay);

  void _toggleTask(String id) {
    final c = _c;
    final task = _tasks.firstWhere((t) => t.id == id);
    if (c != null) {
      c.setTaskDone(id, !task.done);
    } else {
      setState(() => _sampleTasks = [for (final t in _sampleTasks) t.id == id ? t.copyWith(done: !t.done) : t]);
    }
  }

  void _toggleSubject(String id) => setState(() => _selectedSubject = _selectedSubject == id ? null : id);

  Future<void> _addTask() async {
    final c = _c;
    if (c == null) return;
    if (widget.data.subjects.isEmpty) return _addSubject();
    final day = _selectedDate;
    final r = await showTaskSheet(
      context,
      subjects: widget.data.subjects,
      subjectId: _selectedSubject,
      events: widget.data.linkableEventsOn(day),
    );
    if (r is Saved<TaskDraft>) await c.saveTask(day: day, draft: r.value);
  }

  Future<void> _editTask(String id) async {
    final c = _c;
    if (c == null) return;
    final task = _tasks.firstWhere((t) => t.id == id);
    final day = task.onDay ?? _selectedDate;
    final r = await showTaskSheet(
      context,
      subjects: widget.data.subjects,
      initial: task,
      events: widget.data.linkableEventsOn(day),
    );
    switch (r) {
      case Saved(:final value):
        await c.saveTask(existing: task, day: day, draft: value);
      case Deleted():
        await c.deleteTask(id);
      case null:
        break;
    }
  }

  Future<void> _addSubject() async {
    final c = _c;
    if (c == null) return;
    final r = await showSubjectSheet(context, nextPalette: widget.data.subjects.length);
    if (r is Saved<SubjectDraft>) await c.saveSubject(draft: r.value);
  }

  Future<void> _editSubject(Subject s) async {
    final c = _c;
    if (c == null) return;
    final r = await showSubjectSheet(context, initial: s);
    switch (r) {
      case Saved(:final value):
        await c.saveSubject(existing: s, draft: value);
      case Deleted():
        if (_selectedSubject == s.id) setState(() => _selectedSubject = null);
        await c.deleteSubject(s.id);
      case null:
        break;
    }
  }

  Future<void> _editExam() async {
    final c = _c;
    if (c == null) return;
    final exam = await showExamSheet(context, initial: widget.data.exam, today: widget.data.now);
    if (exam != null) await c.saveExam(exam);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final c = _c;
    final accent = data.accent.color;
    final today = data.today;
    final todayTasks = [
      for (final t in _tasks)
        if (t.onDay == today) t,
    ];
    final nowTask = data.nowTask(todayTasks);
    final selectedDate = _selectedDate;
    final dayTasks = [
      for (final t in _tasks)
        if (t.onDay == selectedDate) t,
    ];
    final agenda = buildAgenda(tasks: dayTasks, events: data.eventsOn(selectedDate), subjectId: _selectedSubject);
    final selected = _selectedSubject == null ? null : data.subjectOrNull(_selectedSubject!);
    final visibleTasks = selected == null ? dayTasks : dayTasks.where((t) => t.subjectId == selected.id).toList();
    final doneCount = visibleTasks.where((t) => t.done).length;
    final dayName = Fmt.dayName(selectedDate, today);
    final healthPrompt = data.healthPrompt;
    final onHealthTap = healthPrompt == null ? widget.onOpenHealth : (data.healthPromptTappable ? c?.connect : null);
    final running = data.running;
    final exam = data.exam;

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const AppTabBar(current: AppTab.home),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final grid = TileGrid(constraints.maxWidth);
            final subjectTiles = <Widget>[
              for (final s in data.subjects)
                SubjectTile(
                  size: grid.small,
                  subject: s,
                  progress: data.progressOf(s.id),
                  selected: _selectedSubject == s.id,
                  onTap: () => _toggleSubject(s.id),
                  onLongPress: c == null ? null : () => _editSubject(s),
                ),
              if (c != null) _AddTile(size: grid.small, label: '과목 추가', onTap: _addSubject),
            ];
            final content = SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(AppSpace.screenX, 12, AppSpace.screenX, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(
                    date: data.now,
                    pill: exam == null ? '시험 날짜' : Fmt.dday(data.now, exam.date),
                    pillLabel: exam == null ? '시험 날짜 정하기' : '${exam.name} ${Fmt.dday(data.now, exam.date)}',
                    onPill: c == null ? null : _editExam,
                    changeCount: data.changeCount,
                    onChanges: widget.onOpenChanges,
                  ),
                  const SizedBox(height: AppSpace.section),
                  WeekStrip(
                    weekStart: _weekStart,
                    progress: data.weekProgress,
                    selectedIndex: _selectedDay,
                    accent: accent,
                    onSelect: (i) => setState(() => _selectedDay = i),
                  ),
                  const SizedBox(height: AppSpace.section),
                  _Row(
                    children: [
                      ConditionTile(
                        size: grid.big,
                        condition: data.condition,
                        accent: accent,
                        prompt: healthPrompt,
                        onTap: onHealthTap,
                      ),
                      if (running != null && c != null)
                        RunningTile(
                          size: grid.big,
                          session: running,
                          subject: data.subjectOrNull(running.subjectId),
                          taskTitle: _tasks.where((t) => t.id == running.taskId).firstOrNull?.title,
                          clock: c.clock,
                          onStop: c.stopTimer,
                        )
                      else
                        NowTile(
                          size: grid.big,
                          task: nowTask,
                          subject: nowTask == null ? null : data.subjectOrNull(nowTask.subjectId),
                          isFocusTime: data.nowIsFocusTime,
                          onTap: nowTask == null || c == null
                              ? widget.onOpenTimer
                              : () => c.startTimer(subjectId: nowTask.subjectId, taskId: nowTask.id),
                          emptyText: data.subjects.isEmpty && c != null
                              ? '과목을\n추가해요'
                              : (todayTasks.isEmpty && c != null ? '오늘 할 일을\n추가해요' : '오늘 할 일을\n다 했어요'),
                          onEmptyTap: c == null ? null : (data.subjects.isEmpty ? _addSubject : _addTask),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.gap),
                  _Row(
                    children: [
                      AgendaTile(
                        size: grid.big,
                        title: selected == null ? '$dayName 일정' : '${selected.name} 할 일',
                        doneCount: doneCount,
                        totalCount: visibleTasks.length,
                        entries: agenda,
                        subjectOf: data.subjectOrNull,
                        onToggle: _toggleTask,
                        onAdd: c == null ? null : _addTask,
                        onEdit: c == null ? null : _editTask,
                        emptyText: c != null && visibleTasks.isEmpty ? '+를 눌러\n할 일을 추가해요' : '남은 일정이 없어요',
                        calendarPrompt: c == null || selected != null ? null : data.calendarPrompt,
                        onCalendarTap: c?.connectCalendar,
                      ),
                      FocusTile(
                        size: grid.big,
                        focus: data.focus,
                        minutesByHour: data.focusMinutesByHour,
                        nowHour: data.now.hour,
                        accent: accent,
                        onTap: widget.onOpenTimer,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.gap),
                  _Row(
                    children: [
                      HealthTile(
                        size: grid.small,
                        kind: HealthKind.sleep,
                        value: data.todayHealth.sleepMinutes,
                        trend: data.condition.sleepTrend,
                        onTap: onHealthTap,
                      ),
                      HealthTile(
                        size: grid.small,
                        kind: HealthKind.workout,
                        value: data.todayHealth.workoutMinutes,
                        trend: data.condition.workoutTrend,
                        onTap: onHealthTap,
                      ),
                      HealthTile(
                        size: grid.small,
                        kind: HealthKind.steps,
                        value: data.todayHealth.steps,
                        trend: data.condition.stepsTrend,
                        onTap: onHealthTap,
                      ),
                      HealthTile(
                        size: grid.small,
                        kind: HealthKind.recovery,
                        value: data.todayHealth.hrv,
                        trend: data.condition.recoveryTrend,
                        onTap: onHealthTap,
                      ),
                    ],
                  ),
                  // 과목 타일은 4개씩 줄을 바꿔요. 마지막 줄은 왼쪽부터 채워요.
                  for (var i = 0; i < subjectTiles.length; i += 4) ...[
                    const SizedBox(height: AppSpace.gap),
                    _Row(
                      fill: 4,
                      slot: grid.small,
                      children: subjectTiles.sublist(i, (i + 4).clamp(0, subjectTiles.length)),
                    ),
                  ],
                ],
              ),
            );
            if (c == null) return content;
            return RefreshIndicator(onRefresh: c.refresh, color: AppColors.strong, child: content);
          },
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.children, this.fill, this.slot = 0});
  final List<Widget> children;

  /// 칸 수. 타일이 모자라면 [slot] 폭의 빈 칸으로 채워 왼쪽부터 놓여요.
  final int? fill;
  final double slot;

  @override
  Widget build(BuildContext context) {
    final f = fill;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ...children,
        if (f != null)
          for (var i = children.length; i < f; i++) SizedBox(width: slot),
      ],
    );
  }
}

/// 점선 대신 옅은 회색 바탕에 +가 있는 작은 타일.
class _AddTile extends StatelessWidget {
  const _AddTile({required this.size, required this.label, required this.onTap});
  final double size;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SquareTile(
      size: size,
      color: AppColors.tile,
      radius: AppRadius.smallTile,
      padding: 6,
      onTap: onTap,
      semanticLabel: label,
      child: ExcludeSemantics(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add_rounded, size: 26, color: AppColors.ink),
            const SizedBox(height: 4),
            Text(
              label,
              style: AppType.text(12, weight: FontWeight.w700, color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.date,
    required this.pill,
    required this.pillLabel,
    this.onPill,
    this.changeCount = 0,
    this.onChanges,
  });
  final DateTime date;
  final String pill;
  final String pillLabel;
  final VoidCallback? onPill;
  final int changeCount;
  final VoidCallback? onChanges;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          Expanded(
            child: Text(
              Fmt.dateLong(date),
              style: AppType.text(19, weight: FontWeight.w800),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (changeCount > 0) ...[
            Semantics(
              button: true,
              label: '캘린더 일정 변경 $changeCount개 확인하기',
              excludeSemantics: true,
              child: Material(
                color: AppColors.alert,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: onChanges,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    child: Text(
                      '일정 변경 $changeCount',
                      style: AppType.text(13, weight: FontWeight.w700, color: AppColors.onStrong),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Semantics(
            button: onPill != null,
            label: pillLabel,
            excludeSemantics: true,
            child: Material(
              color: AppColors.strong,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: onPill,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                  child: Text(
                    pill,
                    style: pill.startsWith('D')
                        ? AppType.number(13, color: AppColors.onStrong)
                        : AppType.text(13, weight: FontWeight.w700, color: AppColors.onStrong),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
