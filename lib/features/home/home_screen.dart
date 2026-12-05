import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../data/health/health_source.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/screen_parts.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import '../account/ai_actions.dart';
import '../edit/exam_sheet.dart';
import '../edit/subject_sheet.dart';
import '../calendar/day_actions.dart';
import '../calendar/day_timeline.dart';
import '../edit/task_sheet.dart';
import '../health/health_consent.dart';
import 'home_state.dart';
import 'widgets/big_tiles.dart';
import 'widgets/health_controls.dart';
import 'widgets/now_card.dart';
import 'widgets/reason_line.dart';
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
    this.tabBar,
  });

  final HomeViewData data;
  final HomeController? controller;
  final VoidCallback? onOpenTimer;
  final VoidCallback? onOpenHealth;

  /// 머리의 "일정 변경" 알약을 눌렀을 때.
  final VoidCallback? onOpenChanges;

  /// 아래 탭 바. 없으면 누를 수 없는 탭 바를 그려요(시안 비교용).
  final Widget? tabBar;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  /// 첫 화면에서 위에서부터 차례로 떠오르는 등장(약 1초). "동작 줄이기"면 바로 다 보여요.
  late final AnimationController _entrance = AnimationController(vsync: this, duration: Motion.entrance);
  bool _entered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entered) return;
    _entered = true;
    if (Motion.reduced(context)) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  Widget _in(int i, Widget child) => StaggerIn(animation: _entrance, index: i, child: child);

  /// 예시 데이터일 때만 화면 안에서 체크를 기억해요. 실제 앱은 데이터베이스에 저장해요.
  late List<StudyTask> _sampleTasks = widget.data.tasks;
  late int _selectedDay = widget.data.now.weekday - 1;
  String? _selectedSubject;

  /// 고른 날을 정할 때의 오늘. 앱을 켜 둔 채 자정을 넘기면 새 오늘로 돌아가요.
  late DateTime _today = widget.data.today;

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final today = widget.data.today;
    if (today != _today) {
      _today = today;
      _selectedDay = today.weekday - 1;
    }
    // 고른 과목이 다른 탭에서 지워졌으면 전체로 돌아가요.
    final s = _selectedSubject;
    if (s != null && widget.data.subjectOrNull(s) == null) _selectedSubject = null;
  }

  HomeController? get _c => widget.controller;
  List<StudyTask> get _tasks => _c == null ? _sampleTasks : widget.data.tasks;

  DateTime get _weekStart {
    final now = widget.data.now;
    return DateTime(now.year, now.month, now.day - (now.weekday - 1));
  }

  DayCount _countOn(DateTime day) {
    var done = 0, total = 0;
    for (final t in _tasks) {
      if (t.onDay != day) continue;
      total++;
      if (t.done) done++;
    }
    return DayCount(done, total);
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

  /// 일정 제목을 누르면: 전체 또는 과목 하나를 골라 그 과목 할 일만 봐요(예전 과목 타일 누르기를 옮겨 왔어요).
  Future<void> _pickSubject() async {
    final subjects = widget.data.subjects;
    final picked = await showActionSheet(
      context,
      title: '과목별로 보기',
      actions: [
        SheetAction('전체 일정', icon: Icons.view_agenda_outlined, selected: _selectedSubject == null),
        for (final s in subjects)
          SheetAction(s.name, icon: Icons.circle, color: s.palette.main, selected: _selectedSubject == s.id),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedSubject = picked == 0 ? null : subjects[picked - 1].id);
  }

  /// 건강 알약 아래 줄. 컨디션 타일이 이미 연결 안내를 하니, 여기서는 상태만 짧게 말해요.
  static String _healthStatus(HomeViewData d) {
    if (d.healthFailed) return '읽지 못했어요';
    return switch (d.healthAccess) {
      HealthAccess.granted => d.condition.buildingBaseline ? '기준 쌓는 중' : '연결됨',
      HealthAccess.needsPermission => '연결 안 됨',
      HealthAccess.needsInstall => '설치가 필요해요',
      HealthAccess.unsupported => '이 기기엔 없어요',
      null => '불러오는 중',
    };
  }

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
      day: day,
      now: widget.data.now,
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
      day: day,
      now: widget.data.now,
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

  Future<void> _editExam() async {
    final c = _c;
    if (c == null) return;
    final exam = await showExamSheet(context, initial: widget.data.exam, today: widget.data.now);
    if (exam != null) await c.saveExam(exam);
  }

  @override
  Widget build(BuildContext context) {
    // 화면 폭에서 바로 구해요(페이지를 LayoutBuilder로 감싸면 움직이는 위젯 때문에 매 프레임 다시 배치돼요).
    final grid = TileGrid.of(context);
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
    final selected = _selectedSubject == null ? null : data.subjectOrNull(_selectedSubject!);
    final agenda = buildAgenda(
      tasks: dayTasks,
      events: data.eventsOn(selectedDate),
      subjectId: selected?.id,
      now: selectedDate == today ? data.now : null,
    );
    final visibleTasks = selected == null ? dayTasks : dayTasks.where((t) => t.subjectId == selected.id).toList();
    final doneCount = visibleTasks.where((t) => t.done).length;
    final dayName = Fmt.dayName(selectedDate, today);
    final healthPrompt = data.healthPrompt;
    final onHealthTap = healthPrompt == null
        ? widget.onOpenHealth
        : (data.healthPromptTappable && c != null ? () => connectHealth(context, c) : null);
    final running = data.running;
    final exam = data.exam;
    // 컨디션·집중 시간대는 얇은 타일. 큰 글씨에서는 그만큼 높여요.
    final slimTile = MediaQuery.textScalerOf(context).scale(100).clamp(100.0, 136.0);

    return Scaffold(
      backgroundColor: AppColors.background,
      // 탭 바는 탭 껍데기(MainShell)가 띄워요. 시안 비교용으로 따로 그릴 때만 여기 붙어요.
      // 탭 바를 직접 그릴 때(시안 비교)만 본문을 그 뒤까지 펼쳐요. 앱에서는 탭 껍데기(MainShell)가 맡아요.
      extendBody: widget.tabBar != null,
      bottomNavigationBar: widget.tabBar,
      body: CollapsingTitle(
        title: Fmt.dateLong(data.now),
        child: SafeArea(
          bottom: false,
          child: Builder(
            builder: (context) {
              final content = SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  AppSpace.screenX,
                  12,
                  AppSpace.screenX,
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _in(
                      0,
                      _Header(
                        date: data.now,
                        pill: exam == null ? '시험 날짜' : Fmt.dday(data.now, exam.date),
                        pillLabel: exam == null ? '시험 날짜 정하기' : '${exam.label} ${Fmt.dday(data.now, exam.date)}',
                        onPill: c == null ? null : _editExam,
                        changeCount: data.changeCount,
                        onChanges: widget.onOpenChanges,
                      ),
                    ),
                    const SizedBox(height: AppSpace.section),
                    _in(
                      1,
                      WeekStrip(
                        weekStart: _weekStart,
                        today: today,
                        counts: [
                          for (var i = 0; i < 7; i++)
                            _countOn(DateTime(_weekStart.year, _weekStart.month, _weekStart.day + i)),
                        ],
                        progress: data.weekProgress,
                        selectedIndex: _selectedDay,
                        accent: accent,
                        onSelect: (i) => setState(() => _selectedDay = i),
                      ),
                    ),
                    // 입력창 하나로 할 일 · 일정 · 메모 · 생각(불렛저널). 고른 날에 적어요.
                    if (c != null) ...[
                      const SizedBox(height: 10),
                      _in(1, CaptureBar(onTap: () => openCapture(context, c, selectedDate))),
                    ],
                    const SizedBox(height: AppSpace.section),
                    // 지금 할 일: 화면 폭 전체의 얇은 카드. 시작·완료·미루기가 늘 보여요.
                    _in(
                      2,
                      running != null && c != null
                          ? RunningCard(
                              session: running,
                              subject: data.subjectOrNull(running.subjectId),
                              taskTitle: _tasks.where((t) => t.id == running.taskId).firstOrNull?.title,
                              clock: c.clock,
                              onStop: c.stopTimer,
                            )
                          : NowCard(
                              task: nowTask,
                              subject: nowTask == null ? null : data.subjectOrNull(nowTask.subjectId),
                              isFocusTime: data.nowIsFocusTime,
                              onStart: nowTask == null
                                  ? null
                                  : (c == null
                                        ? widget.onOpenTimer
                                        : () => c.startTimer(subjectId: nowTask.subjectId, taskId: nowTask.id)),
                              onDone: nowTask == null || c == null ? null : () => c.setTaskDone(nowTask.id, true),
                              onPostpone: nowTask == null || c == null ? null : () => postponeMenu(context, c, nowTask),
                              emptyText: data.subjects.isEmpty && c != null
                                  ? '과목을 추가해요'
                                  : (todayTasks.isEmpty && c != null ? '오늘 할 일을 추가해요' : '오늘 할 일을 다 했어요'),
                              onEmptyTap: c == null ? null : (data.subjects.isEmpty ? _addSubject : _addTask),
                            ),
                    ),
                    // 왜 지금 이 할 일인지 한 줄. 서버가 있는 빌드면 "AI로 쓰기"(하루 3번)도 붙어요.
                    if (running == null && nowTask != null)
                      _in(
                        2,
                        NowReasonLine(
                          data: data,
                          task: nowTask,
                          account: c?.account,
                          onAi: c == null ? null : () => writeAiReason(context, c, nowTask),
                        ),
                      ),
                    // 고른 날 일정: 시간순 세로 목록(남은 것만). 제목을 누르면 과목별로 봐요.
                    _in(
                      3,
                      _AgendaHeader(
                        title: selected == null ? '$dayName 일정' : '${selected.name} 할 일',
                        doneCount: doneCount,
                        totalCount: visibleTasks.length,
                        onTitleTap: data.subjects.isEmpty ? null : _pickSubject,
                      ),
                    ),
                    // 계획이 틀어졌을 때: 밀린 할 일을 한 번에 빈 시간으로(캘린더 일정은 그대로).
                    if (c != null && selected == null && selectedDate == today && data.overdue.isNotEmpty) ...[
                      SlimAction(
                        icon: Icons.auto_fix_high_rounded,
                        label: '밀린 할 일 ${data.overdue.length}개 · 빈 시간에 다시 놓기',
                        strong: true,
                        onTap: () => replanNow(context, c),
                      ),
                      const SizedBox(height: 8),
                    ],
                    _in(
                      4,
                      DayTimeline(
                        day: selectedDate,
                        tasks: [
                          for (final e in agenda)
                            if (e.task != null) e.task!,
                        ],
                        events: [
                          for (final e in agenda)
                            if (e.event != null) e.event!,
                        ],
                        subjectOf: data.subjectOrNull,
                        now: selectedDate == today ? data.now : null,
                        onToggle: (t) => _toggleTask(t.id),
                        onEdit: c == null ? null : (t) => _editTask(t.id),
                        onAdd: c == null ? null : _addTask,
                        emptyText: c != null && visibleTasks.isEmpty ? '할 일을 추가해요' : '남은 일정이 없어요',
                        notes: selected == null ? data.notesOn(selectedDate) : const [],
                        onEditEvent: c == null ? null : (e) => editAppEvent(context, c, e),
                        onEditNote: c == null ? null : (n) => editNote(context, c, n),
                      ),
                    ),
                    if (c != null && selected == null && showsReview(data, selectedDate)) ...[
                      const SizedBox(height: 8),
                      SlimAction(
                        icon: Icons.edit_note_rounded,
                        label: switch (data.reviewOn(selectedDate)) {
                          final r? => '회고 · ${r.body}',
                          null => '$dayName 돌아보기 · 한 일, 못 한 일, 한 줄',
                        },
                        onTap: () => openReview(context, c, selectedDate),
                      ),
                    ],
                    if (c != null && selected == null && data.calendarPrompt != null) ...[
                      const SizedBox(height: 8),
                      _PromptRow(label: data.calendarPrompt!, onTap: c.connectCalendar),
                    ],
                    const SizedBox(height: AppSpace.gap),
                    TileRow(
                      children: [
                        _in(
                          5,
                          ConditionTile(
                            size: grid.big,
                            height: slimTile,
                            condition: data.condition,
                            accent: accent,
                            prompt: healthPrompt,
                            onTap: onHealthTap,
                          ),
                        ),
                        _in(
                          5,
                          FocusTile(
                            size: grid.big,
                            height: slimTile,
                            focus: data.focus,
                            minutesByHour: data.focusMinutesByHour,
                            nowHour: data.now.hour,
                            accent: accent,
                            onTap: widget.onOpenTimer,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.gap),
                    // 확정 시안: iOS 제어센터처럼 세로 막대(수면·운동), 원(걸음·회복), 알약(건강 앱).
                    HealthControls(
                      unit: grid.small,
                      health: data.todayHealth,
                      condition: data.condition,
                      status: _healthStatus(data),
                      entrance: _entrance,
                      onTap: onHealthTap,
                    ),
                  ],
                ),
              );
              if (c == null) return content;
              // 당겨서 새로 고침: iOS는 회전 표시, 안드로이드는 머티리얼 원.
              return RefreshIndicator.adaptive(onRefresh: c.refresh, color: AppColors.strong, child: content);
            },
          ),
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
              // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
              onTap: onChanges,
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
            onTap: onPill,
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

/// 일정 목록 위 한 줄: 제목(누르면 과목별로 보기 ▾)과 완료 수.
class _AgendaHeader extends StatelessWidget {
  const _AgendaHeader({required this.title, required this.doneCount, required this.totalCount, this.onTitleTap});
  final String title;
  final int doneCount;
  final int totalCount;
  final VoidCallback? onTitleTap;

  @override
  Widget build(BuildContext context) {
    final titleText = Text(
      title,
      style: AppType.text(15, weight: FontWeight.w800),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.section, bottom: 6),
      child: Row(
        children: [
          Flexible(
            child: onTitleTap == null
                ? Semantics(header: true, child: titleText)
                : Semantics(
                    button: true,
                    header: true,
                    label: '$title, 과목별로 보기',
                    excludeSemantics: true,
                    onTap: onTitleTap,
                    child: InkWell(
                      onTap: onTitleTap,
                      borderRadius: BorderRadius.circular(8),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 36),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(child: titleText),
                            const Icon(Icons.expand_more_rounded, size: 20, color: AppColors.inkMuted),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          Semantics(
            label: '$totalCount개 중 $doneCount개 완료',
            excludeSemantics: true,
            child: Swap(
              value: '$doneCount/$totalCount',
              child: Text('$doneCount/$totalCount', style: AppType.number(14, color: AppColors.inkMuted)),
            ),
          ),
        ],
      ),
    );
  }
}

/// "캘린더 일정 불러오기" 같은 얇은 안내 줄.
class _PromptRow extends StatelessWidget {
  const _PromptRow({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: AppColors.tile,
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
                  const Icon(Icons.calendar_month_rounded, size: 20, color: AppColors.ink),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(label, style: AppType.text(14, weight: FontWeight.w700)),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.ink),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
