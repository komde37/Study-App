import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../domain/format.dart';
import '../../domain/models.dart';
import 'home_state.dart';
import 'widgets/app_tab_bar.dart';
import 'widgets/big_tiles.dart';
import 'widgets/small_tiles.dart';
import 'widgets/week_strip.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.data,
    this.onOpenTimer,
    this.onOpenHealth,
    this.onConnectHealth,
    this.onRefresh,
  });

  final HomeViewData data;
  final VoidCallback? onOpenTimer;
  final VoidCallback? onOpenHealth;

  /// 건강앱이 아직 연결되지 않았을 때 건강 타일을 누르면 불러요.
  final VoidCallback? onConnectHealth;

  /// 아래로 당겨 새로고침.
  final Future<void> Function()? onRefresh;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late List<StudyTask> _tasks = widget.data.tasks;
  late int _selectedDay = widget.data.now.weekday - 1;
  String? _selectedSubject;

  void _toggleTask(String id) {
    setState(() {
      _tasks = [for (final t in _tasks) t.id == id ? t.copyWith(done: !t.done) : t];
    });
  }

  void _toggleSubject(String id) {
    setState(() => _selectedSubject = _selectedSubject == id ? null : id);
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final accent = data.accent.color;
    final nowTask = data.nowTask(_tasks);
    final agenda = buildAgenda(tasks: _tasks, events: data.events, subjectId: _selectedSubject);
    final selected = _selectedSubject == null ? null : data.subject(_selectedSubject!);
    final visibleTasks = selected == null ? _tasks : _tasks.where((t) => t.subjectId == selected.id).toList();
    final doneCount = visibleTasks.where((t) => t.done).length;
    final healthPrompt = data.healthPrompt;
    final onHealthTap = healthPrompt == null
        ? widget.onOpenHealth
        : (data.healthPromptTappable ? widget.onConnectHealth : null);

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const AppTabBar(current: AppTab.home),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final grid = TileGrid(constraints.maxWidth);
            final content = SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(AppSpace.screenX, 12, AppSpace.screenX, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Header(date: data.now, dday: Fmt.dday(data.now, data.examDate)),
                  const SizedBox(height: AppSpace.section),
                  WeekStrip(
                    weekStart: data.now.subtract(Duration(days: data.now.weekday - 1)),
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
                      NowTile(
                        size: grid.big,
                        task: nowTask,
                        subject: nowTask == null ? null : data.subject(nowTask.subjectId),
                        isFocusTime: data.nowIsFocusTime,
                        onTap: widget.onOpenTimer,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.gap),
                  _Row(
                    children: [
                      AgendaTile(
                        size: grid.big,
                        title: selected == null ? '오늘 일정' : '${selected.name} 할 일',
                        doneCount: doneCount,
                        totalCount: visibleTasks.length,
                        entries: agenda,
                        subjectOf: data.subject,
                        onToggle: _toggleTask,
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
                  const SizedBox(height: AppSpace.gap),
                  _Row(
                    children: [
                      for (final s in data.subjects.take(4))
                        SubjectTile(
                          size: grid.small,
                          subject: s,
                          progress: data.progressOf(s.id),
                          selected: _selectedSubject == s.id,
                          onTap: () => _toggleSubject(s.id),
                        ),
                    ],
                  ),
                ],
              ),
            );
            final refresh = widget.onRefresh;
            if (refresh == null) return content;
            return RefreshIndicator(onRefresh: refresh, color: AppColors.strong, child: content);
          },
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: children);
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.date, required this.dday});
  final DateTime date;
  final String dday;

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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(color: AppColors.strong, borderRadius: BorderRadius.circular(AppRadius.pill)),
            child: Text(dday, style: AppType.number(13, color: AppColors.onStrong)),
          ),
        ],
      ),
    );
  }
}
