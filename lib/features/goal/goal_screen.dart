import 'package:material_ui/material_ui.dart';

import '../../app/account_controller.dart';
import '../../app/home_controller.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/screen_parts.dart';
import '../../design/widgets/sheet.dart';
import '../../design/widgets/square_tile.dart';
import '../../domain/format.dart';
import '../../domain/goal_nudge.dart';
import '../../domain/models.dart';
import '../account/account_sheet.dart';
import '../account/ai_actions.dart';
import '../calendar/day_actions.dart' show SlimAction;
import '../edit/exam_sheet.dart';
import '../edit/subject_sheet.dart';

/// 설정 탭(예전 "목표" 탭): 분류, 다가오는 날, 하루 집중 목표(정할 때만), 포인트 색, 계정과 AI.
/// 컨디션 제안은 하루 집중 목표를 정했을 때만 보여요(목표가 없으면 늘리고 줄일 것도 없어서요).
class GoalScreen extends StatelessWidget {
  const GoalScreen({super.key, required this.controller, this.tabBar});

  final HomeController controller;
  final Widget? tabBar;

  static const _accentNames = {AccentColor.blue: '파랑', AccentColor.red: '빨강', AccentColor.purple: '보라'};

  Future<void> _editExam(BuildContext context) async {
    final data = controller.data;
    final r = await showExamSheet(context, initial: data.exam, today: data.now);
    switch (r) {
      case Saved(:final value):
        await controller.saveExam(value);
      case Deleted():
        await controller.clearExam();
      case null:
    }
  }

  Future<void> _addSubject(BuildContext context) async {
    final r = await showSubjectSheet(context, nextPalette: controller.data.subjects.length);
    if (r is Saved<SubjectDraft>) await controller.saveSubject(draft: r.value);
  }

  Future<void> _editSubject(BuildContext context, Subject s) async {
    final r = await showSubjectSheet(context, initial: s);
    switch (r) {
      case Saved(:final value):
        await controller.saveSubject(existing: s, draft: value);
      case Deleted():
        await controller.deleteSubject(s.id);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    // 화면 폭에서 바로 구해요(페이지를 LayoutBuilder로 감싸면 움직이는 위젯 때문에 매 프레임 다시 배치돼요).
    final grid = TileGrid.of(context);
    final c = controller;
    final data = c.data;
    final study = c.studyState;
    final today = data.today;
    final base = study.dailyGoalMinutes;

    return Scaffold(
      backgroundColor: AppColors.background,
      // 탭 바를 직접 그릴 때(시안 비교)만 본문을 그 뒤까지 펼쳐요. 앱에서는 탭 껍데기(MainShell)가 맡아요.
      extendBody: tabBar != null,
      bottomNavigationBar: tabBar,
      body: CollapsingTitle(
        title: '설정',
        child: SafeArea(
          bottom: false,
          child: Builder(
            builder: (context) {
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppSpace.screenX,
                  12,
                  AppSpace.screenX,
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ScreenTitle('설정'),
                    // 추가 버튼은 분류가 몇 개든 이름 옆 같은 자리에 있어요(칸 끝에 두면 넷째마다 새 줄로 밀려나요).
                    SectionLabel(
                      '분류',
                      action: SectionAction(
                        icon: Icons.add_rounded,
                        label: '추가',
                        semanticLabel: '분류 추가',
                        onTap: () => _addSubject(context),
                      ),
                    ),
                    if (data.subjects.isEmpty)
                      Text('아직 분류가 없어요. 할 일을 나눠 보고 싶을 때 추가해요.', style: AppType.text(13, color: AppColors.inkMuted))
                    else
                      TileWrap(
                        perRow: 4,
                        slot: grid.small,
                        children: [
                          for (final s in data.subjects)
                            _SubjectGoalTile(
                              size: grid.small,
                              subject: s,
                              share: base == 0 ? 0 : s.dailyGoalMinutes / base,
                              onTap: () => _editSubject(context, s),
                            ),
                        ],
                      ),
                    const SectionLabel('다가오는 날 · 하루 집중 목표'),
                    TileRow(
                      children: [
                        _ExamTile(size: grid.big, exam: data.exam, today: today, onTap: () => _editExam(context)),
                        _DailyGoalTile(size: grid.big, base: base, today: study.goalOn(today)),
                      ],
                    ),
                    if (base > 0) ...[
                      const SizedBox(height: AppSpace.gap),
                      TileRow(
                        children: [
                          _NudgeTile(
                            size: grid.big,
                            accent: data.accent.color,
                            score: data.healthPrompt == null ? data.condition.score : null,
                            nudge: data.goalNudge,
                            answered: study.goalAdjust[today],
                            suggestOn: study.suggestGoals,
                            onAnswer: (accept) => c.answerGoalNudge(accept: accept),
                          ),
                          _SuggestTile(
                            size: grid.big,
                            on: study.suggestGoals,
                            onTap: () => c.setSuggestGoals(!study.suggestGoals),
                          ),
                        ],
                      ),
                    ],
                    const SectionLabel('포인트 색'),
                    Row(
                      children: [
                        for (final (i, a) in AccentColor.values.indexed) ...[
                          if (i > 0) const SizedBox(width: AppSpace.gap),
                          Expanded(
                            child: _AccentChip(
                              color: a.color,
                              name: _accentNames[a]!,
                              selected: a == data.accent,
                              onTap: () => c.setAccent(a),
                            ),
                          ),
                        ],
                      ],
                    ),
                    // 서버가 있는 빌드에서만: 로그인 · 동기화, AI 이유 문구 동의.
                    if (c.account case final account?) ...[
                      const SectionLabel('계정과 AI'),
                      _AccountSection(account: account),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 계정(로그인 · 동기화)과 AI 이유 문구 켜고 끄기. 얇은 줄 두 개예요.
class _AccountSection extends StatelessWidget {
  const _AccountSection({required this.account});
  final AccountController account;

  Future<void> _toggleAi(BuildContext context) async {
    if (account.aiConsent) return account.setAiConsent(false);
    // 켤 때는 보내는 값을 먼저 보여 줘요.
    if (await showAiConsentSheet(context)) await account.setAiConsent(true);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) {
        final a = account;
        final email = a.account?.email;
        final sync = a.syncing
            ? '맞추는 중'
            : a.syncFailed
            ? '맞추지 못함'
            : a.lastSync == null
            ? '아직 맞추지 않음'
            : '${Fmt.time(a.lastSync!)}에 맞춤';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SlimAction(
              icon: a.signedIn ? Icons.sync_rounded : Icons.login_rounded,
              label: a.signedIn ? '${email ?? '로그인함'} · $sync' : '로그인 · 다른 폰과 기록 맞추기',
              onTap: () => showAccountSheet(context, a),
            ),
            const SizedBox(height: 8),
            Semantics(
              toggled: a.aiConsent,
              child: SlimAction(
                icon: Icons.auto_awesome_rounded,
                label: a.aiConsent ? 'AI 이유 문구 · 켜짐' : 'AI 이유 문구 · 꺼짐',
                onTap: () => _toggleAi(context),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 다가오는 날 D-day 큰 타일(검은 바탕). 누르면 고치거나 지워요.
class _ExamTile extends StatelessWidget {
  const _ExamTile({required this.size, required this.exam, required this.today, required this.onTap});
  final double size;
  final ExamInfo? exam;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = exam;
    final dday = e == null ? null : Fmt.dday(today, e.date);
    final date = e == null ? null : '${e.date.year}년 ${e.date.month}월 ${e.date.day}일';
    return SquareTile(
      size: size,
      color: AppColors.strong,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: e == null ? '다가오는 날 정하기' : '${e.label} $dday, $date, 고치기',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.flag_rounded, size: 18, color: AppColors.onStrong),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    e?.label ?? '다가오는 날',
                    style: AppType.text(13, weight: FontWeight.w700, color: AppColors.onStrongMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.edit_outlined, size: 16, color: AppColors.onStrongMuted),
              ],
            ),
            const Spacer(),
            if (dday == null)
              Text(
                '다가오는 날\n정하기',
                style: AppType.text(20, weight: FontWeight.w800, color: AppColors.onStrong),
              )
            else ...[
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Swap(
                  value: dday,
                  alignment: Alignment.centerLeft,
                  child: Text(dday, style: AppType.number(34, color: AppColors.onStrong)),
                ),
              ),
              const SizedBox(height: 4),
              Text(date!, style: AppType.text(13, color: AppColors.onStrongMuted), maxLines: 2),
            ],
          ],
        ),
      ),
    );
  }
}

/// 하루 목표(과목 목표의 합). 오늘만 컨디션 제안으로 바꿨으면 오늘 값도 보여 줘요.
class _DailyGoalTile extends StatelessWidget {
  const _DailyGoalTile({required this.size, required this.base, required this.today});
  final double size;
  final int base;
  final int today;

  @override
  Widget build(BuildContext context) {
    final diff = today - base;
    final note = base == 0
        ? '정하지 않아도 돼요. 분류마다 정하면 더해져요'
        : diff == 0
        ? '분류 목표를 더한 값'
        : '오늘은 ${Fmt.hoursMinutes(today.toDouble())} (${diff > 0 ? '+' : '−'}${Fmt.duration(diff.abs().toDouble())})';
    return SquareTile(
      size: size,
      color: AppColors.tile,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      semanticLabel: base == 0 ? '하루 집중 목표 없음, $note' : '하루 집중 목표 ${Fmt.duration(base.toDouble())}, $note',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.timer_outlined, size: 18, color: AppColors.ink),
                const SizedBox(width: 6),
                // 좁은 폰 · 큰 글씨에서도 한 줄에 들어가게 줄여요.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('하루 집중 목표', style: AppType.text(13, weight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    // 과목 목표를 바꾸면 합계가 위아래로 바뀌어요.
                    child: Swap(
                      value: base,
                      alignment: Alignment.centerLeft,
                      child: base == 0
                          ? Text('없음', style: AppType.text(30, weight: FontWeight.w800))
                          : Text(Fmt.hoursMinutes(base.toDouble()), style: AppType.number(34)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // 좁은 폰 · 큰 글씨에서 세 줄이 되면 중간에 자르지 않고 통째로 줄여요.
                  Flexible(
                    child: Swap(
                      value: note,
                      alignment: Alignment.centerLeft,
                      child: FitParagraph(
                        note,
                        style: AppType.text(
                          13,
                          weight: diff == 0 ? FontWeight.w400 : FontWeight.w700,
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 오늘 컨디션 제안. 답하지 않았으면 받아들이기·그대로 버튼이 있어요.
class _NudgeTile extends StatelessWidget {
  const _NudgeTile({
    required this.size,
    required this.accent,
    required this.score,
    required this.nudge,
    required this.answered,
    required this.suggestOn,
    required this.onAnswer,
  });

  final double size;
  final Color accent;
  final int? score;
  final GoalNudge? nudge;

  /// 오늘 답했으면 더한 분(거절은 0). 아직이면 null.
  final int? answered;
  final bool suggestOn;
  final ValueChanged<bool> onAnswer;

  String get _title => score == null ? '오늘 컨디션' : '컨디션 $score점';

  String get _body {
    final a = answered;
    if (nudge == GoalNudge.up) return '평소보다 좋아요. 오늘 집중 목표를 30분 늘릴까요?';
    if (nudge == GoalNudge.down) return '평소보다 지쳐 보여요. 오늘 집중 목표를 30분 줄일까요?';
    if (a != null && a > 0) return '오늘 집중 목표를 ${Fmt.duration(a.toDouble())} 늘렸어요.';
    if (a != null && a < 0) return '오늘 집중 목표를 ${Fmt.duration(-a.toDouble())} 줄였어요.';
    if (a != null) return '오늘은 집중 목표를 그대로 둬요.';
    if (!suggestOn) return '제안을 끄면 집중 목표가 늘 그대로예요.';
    if (score == null) return '건강 기록이 쌓이면 컨디션에 맞춰 제안해요.';
    return '평소와 비슷해서 오늘 집중 목표는 그대로예요.';
  }

  @override
  Widget build(BuildContext context) {
    final n = nudge;
    return SquareTile(
      size: size,
      color: n == null ? AppColors.tile : AppColors.background,
      borderColor: n == null ? null : accent,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Semantics(
              container: true,
              label: '$_title. $_body',
              excludeSemantics: true,
              child: ScaleDownBox(
                width: size - AppSpace.bigTilePadding * 2,
                alignment: Alignment.topLeft,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.monitor_heart_outlined, size: 18, color: n == null ? AppColors.ink : accent),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _title,
                            style: AppType.text(13, weight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // 답하면 제안 문구가 결과 문구로 살짝 밀려 바뀌어요.
                    Swap(
                      value: _body,
                      alignment: Alignment.topLeft,
                      distance: 0.15,
                      child: Text(
                        _body,
                        style: AppType.text(
                          13,
                          color: n == null ? AppColors.inkMuted : AppColors.ink,
                        ).copyWith(height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // 답하면 버튼 줄이 접혀 들어가요.
          SmoothSize(
            alignment: Alignment.topCenter,
            child: n == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SmallButton(
                            label: n == GoalNudge.up ? '늘리기' : '줄이기',
                            spoken: n == GoalNudge.up ? '오늘 집중 목표 30분 늘리기' : '오늘 집중 목표 30분 줄이기',
                            color: AppColors.strong,
                            textColor: AppColors.onStrong,
                            onTap: () => onAnswer(true),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _SmallButton(
                            label: '그대로',
                            spoken: '오늘 집중 목표 그대로 두기',
                            color: AppColors.tile,
                            textColor: AppColors.ink,
                            onTap: () => onAnswer(false),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.label,
    required this.spoken,
    required this.color,
    required this.textColor,
    required this.onTap,
  });
  final String label;
  final String spoken;
  final Color color;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: spoken,
      excludeSemantics: true,
      // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
      onTap: onTap,
      child: Pressable(
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: SizedBox(
              height: 40,
              child: Center(
                child: Text(
                  label,
                  style: AppType.text(13, weight: FontWeight.w800, color: textColor),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 컨디션 제안 켜고 끄기.
class _SuggestTile extends StatelessWidget {
  const _SuggestTile({required this.size, required this.on, required this.onTap});
  final double size;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: on,
      child: SquareTile(
        size: size,
        color: AppColors.tile,
        radius: AppRadius.bigTile,
        padding: AppSpace.bigTilePadding,
        onTap: onTap,
        semanticLabel: '컨디션 제안, 80점 이상이면 30분 늘리고 50점 아래면 30분 줄이자고 물어봐요',
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('컨디션 제안', style: AppType.text(13, weight: FontWeight.w700)),
                  ),
                  _Switch(on: on),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: FitParagraph(
                  '80점 이상이면 +30분, 50점 아래면 −30분. 바꾸기 전에 꼭 물어봐요.',
                  style: AppType.text(12, color: AppColors.inkMuted).copyWith(height: 1.4),
                ),
              ),
              Text(
                on ? '켜짐' : '꺼짐',
                style: AppType.text(15, weight: FontWeight.w800, color: on ? AppColors.ink : AppColors.inkMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 타일 안의 작은 켜기·끄기 표시(누르는 곳은 타일 전체예요).
class _Switch extends StatelessWidget {
  const _Switch({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    // 손잡이가 살짝 넘쳤다가 제자리에 붙어요(스프링 느낌).
    return AnimatedContainer(
      duration: Motion.of(context, Motion.short),
      curve: Motion.springy,
      width: 40,
      height: 24,
      padding: const EdgeInsets.all(3),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? AppColors.strong : AppColors.barIdle,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Container(
        width: 18,
        height: 18,
        decoration: const BoxDecoration(color: AppColors.onStrong, shape: BoxShape.circle),
      ),
    );
  }
}

/// 분류 작은 타일(분류 색 바탕). 하루 집중 목표를 정했으면 목표와 비율도 보여요. 누르면 고쳐요.
class _SubjectGoalTile extends StatelessWidget {
  const _SubjectGoalTile({required this.size, required this.subject, required this.share, required this.onTap});
  final double size;
  final Subject subject;
  final double share;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = subject.palette;
    final pct = (share * 100).round();
    final goal = subject.dailyGoalMinutes.toDouble();
    return SquareTile(
      size: size,
      color: p.tint,
      radius: AppRadius.smallTile,
      padding: AppSpace.smallTilePadding,
      onTap: onTap,
      semanticLabel: goal > 0 ? '${subject.name} 하루 ${Fmt.duration(goal)}, 전체의 $pct%, 고치기' : '${subject.name}, 고치기',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              subject.name,
              style: AppType.text(12, weight: FontWeight.w700, color: p.main),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (goal > 0)
              TileFooter(
                children: [
                  Text(Fmt.hoursMinutes(goal), style: AppType.number(17)),
                  Text(
                    '$pct%',
                    style: AppType.number(12, weight: FontWeight.w500, color: AppColors.inkMuted),
                  ),
                ],
              )
            else
              Icon(Icons.label_outline_rounded, size: 18, color: p.main),
          ],
        ),
      ),
    );
  }
}

/// 포인트 색 고르기: 색 원과 이름이 나란한 얇은 가로 칸.
class _AccentChip extends StatelessWidget {
  const _AccentChip({required this.color, required this.name, required this.selected, required this.onTap});
  final Color color;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '포인트 색 $name',
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        scale: 0.97,
        child: Material(
          color: AppColors.background,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(AppRadius.smallTile),
            side: BorderSide(color: selected ? AppColors.strong : AppColors.tile, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 48,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      child: selected ? const Icon(Icons.check_rounded, size: 15, color: AppColors.onStrong) : null,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(name, maxLines: 1, style: AppType.text(14, weight: FontWeight.w700)),
                      ),
                    ),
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
