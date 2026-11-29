import 'package:material_ui/material_ui.dart';

import '../../data/planner_controller.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../domain/dates.dart';
import '../timer/timer_screen.dart' show minutesLabel;

/// 시험일, 하루 목표, 과목별 목표, 예시 데이터 지우기.
class GoalScreen extends StatelessWidget {
  const GoalScreen({super.key, required this.controller});

  final PlannerController controller;

  Future<void> pickExamDate(BuildContext context) async {
    final today = controller.today;
    final initial = controller.examDate.isBefore(today)
        ? today
        : controller.examDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: DateTime(today.year + 3, today.month, today.day),
    );
    if (picked != null) await controller.setExamDate(picked);
  }

  Future<void> confirmClearSample(BuildContext context) async {
    final ok = await showAppDialog<bool>(
      context,
      (context) => AlertDialog(
        title: const Text('예시 데이터를 지울까요?'),
        content: const Text('처음에 넣어 둔 예시 할 일과 집중 기록만 지워요. 과목과 직접 넣은 기록은 남아요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('지우기'),
          ),
        ],
      ),
    );
    if (ok == true) await controller.clearSampleData();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        if (!c.loaded) return const Center(child: CircularProgressIndicator());
        final d = c.examDate;
        final subjectTotal = c.subjects.fold(
          0,
          (sum, s) => sum + s.goalMinutes,
        );
        return CollapsingTitle(
          title: '목표',
          child: SafeArea(
            bottom: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Text(
                  '목표',
                  style: AppText.body(
                    size: 28,
                    weight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 16),
                _Card(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '시험일',
                              style: AppText.body(
                                size: 13,
                                color: AppColors.subText,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Swap(
                              value: d,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '${d.year}년 ${d.month}월 ${d.day}일',
                                style: AppText.body(
                                  size: 18,
                                  weight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Swap(
                              value: daysUntil(c.today, d),
                              alignment: Alignment.centerLeft,
                              child: Text(
                                ddayLabel(daysUntil(c.today, d)),
                                style: AppText.number(size: 14),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => pickExamDate(context),
                        child: const Text('바꾸기'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _Card(
                  child: _Stepper(
                    title: '하루 목표',
                    value: minutesLabel(c.dailyGoalMinutes),
                    onMinus: c.dailyGoalMinutes > 30
                        ? () => c.setDailyGoal(c.dailyGoalMinutes - 30)
                        : null,
                    onPlus: () => c.setDailyGoal(c.dailyGoalMinutes + 30),
                  ),
                ),
                const SizedBox(height: 10),
                _Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '과목별 하루 목표',
                        style: AppText.body(size: 13, color: AppColors.subText),
                      ),
                      const SizedBox(height: 4),
                      for (final s in c.subjects)
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: s.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _Stepper(
                                title: s.name,
                                value: minutesLabel(s.goalMinutes),
                                onMinus: s.goalMinutes > 0
                                    ? () => c.setSubjectGoal(
                                        s.id,
                                        s.goalMinutes - 30,
                                      )
                                    : null,
                                onPlus: () =>
                                    c.setSubjectGoal(s.id, s.goalMinutes + 30),
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 4),
                      Swap(
                        value: '$subjectTotal-${c.dailyGoalMinutes}',
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '과목 목표 합계 ${minutesLabel(subjectTotal)}'
                          '${subjectTotal == c.dailyGoalMinutes ? '' : ' · 하루 목표와 달라요'}',
                          style: AppText.body(
                            size: 12,
                            color: AppColors.subText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // 예시 데이터를 지우면 카드가 접히며 사라져요.
                AnimatedSize(
                  duration: Motion.of(context, Motion.medium),
                  curve: Motion.emphasized,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: Motion.of(context, Motion.short),
                    child: !c.hasSampleData
                        ? const SizedBox(
                            width: double.infinity,
                            key: ValueKey('none'),
                          )
                        : Padding(
                            key: const ValueKey('sample'),
                            padding: const EdgeInsets.only(top: 10),
                            child: _Card(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '예시 데이터',
                                    style: AppText.body(
                                      size: 15,
                                      weight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '처음 화면이 비어 보이지 않게 예시 할 일과 지난 2주 집중 기록을 넣어 뒀어요. '
                                    '직접 쓰기 시작할 때 지워 주세요.',
                                    style: AppText.body(
                                      size: 13,
                                      color: AppColors.subText,
                                      height: 1.5,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  OutlinedButton(
                                    onPressed: () =>
                                        confirmClearSample(context),
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size.fromHeight(48),
                                    ),
                                    child: const Text('예시 데이터 지우기'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '건강 타일의 값(수면, 운동, 걸음, 회복)은 건강앱 연결 전까지 예시 값이에요.',
                  style: AppText.body(
                    size: 12,
                    color: AppColors.subText,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: ShapeDecoration(
        color: AppColors.tile,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(AppRadius.small),
        ),
      ),
      child: child,
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.title,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  final String title;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: AppText.body(size: 15, weight: FontWeight.w700),
          ),
        ),
        IconButton(
          onPressed: onMinus,
          tooltip: '$title 30분 줄이기',
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 84,
          child: Swap(
            value: value,
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: AppText.body(size: 15, weight: FontWeight.w700),
            ),
          ),
        ),
        IconButton(
          onPressed: onPlus,
          tooltip: '$title 30분 늘리기',
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
