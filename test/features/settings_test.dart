import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/data/health/health_source.dart';

import '../support/fake_health_source.dart';

/// 3차(범용 일정 앱): 공부 시간 관리는 고를 때만 쓰는 보조 기능이에요.
/// 처음 쓰는 사람에게는 하루 목표 · 컨디션 제안 · 공부 표현이 먼저 나오지 않아요.
void main() {
  final today = DateTime(2026, 11, 28);
  final now = DateTime(2026, 11, 28, 14, 10);

  void setUpView(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  int visibleBadges(WidgetTester tester) =>
      tester.widgetList<Badge>(find.byType(Badge)).where((b) => b.isLabelVisible).length;

  testWidgets('설정 탭: 분류 · 다가오는 날이 먼저, 하루 집중 목표를 정하기 전에는 컨디션 제안이 없어요', (tester) async {
    setUpView(tester);
    final handle = tester.ensureSemantics();
    // 어젯밤 푹 자서 컨디션이 아주 좋아도, 목표가 없으면 늘리자고 묻지 않아요.
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 645, hrv: 78)),
      clock: () => now,
    );
    await tester.runAsync(c.refresh);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    expect(c.data.goalNudge, isNull);
    expect(visibleBadges(tester), 0);

    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    expect(find.text('분류'), findsOneWidget);
    expect(find.bySemanticsLabel('다가오는 날 정하기'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^하루 집중 목표 없음')), findsOneWidget);
    expect(find.text('없음'), findsOneWidget);
    expect(find.text('컨디션 제안'), findsNothing);
    expect(find.textContaining('공부'), findsNothing);
    expect(find.textContaining('시험'), findsNothing);

    // 분류는 이름과 색만 정해도 돼요(하루 집중 목표는 기본 "목표 없음").
    await tester.tap(find.bySemanticsLabel('분류 추가'));
    await tester.pumpAndSettle();
    expect(find.text('목표 없음'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '업무');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(c.data.subjects.single.dailyGoalMinutes, 0);
    expect(find.bySemanticsLabel('업무, 고치기'), findsOneWidget);
    expect(find.text('컨디션 제안'), findsNothing);

    // 타이머 탭도 "공부"가 아니라 "집중"이고, 목표가 없으면 시간만 보여요.
    await tester.tap(find.byTooltip('타이머'));
    await tester.pumpAndSettle();
    expect(find.text('오늘 집중'), findsOneWidget);
    expect(find.text('목표 없음'), findsOneWidget);
    // 목표 없는 분류는 다 찬 링(100%)이 아니라 오늘 잰 시간을 보여요.
    expect(find.bySemanticsLabel('업무 오늘 0분 집중, 목표 없음, 타이머 시작'), findsOneWidget);
    expect(find.text('100'), findsNothing);
    expect(find.textContaining('공부'), findsNothing);

    // 목표 없는 분류로 재는 동안에도 "목표 100%"라고 하지 않아요.
    await tester.tap(find.bySemanticsLabel('업무 오늘 0분 집중, 목표 없음, 타이머 시작'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.bySemanticsLabel(RegExp(r'^업무 타이머 [0-9:]+$')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('목표 [0-9]+%')), findsNothing);
    await tester.tap(find.bySemanticsLabel('업무 오늘 0분 집중, 목표 없음, 타이머 멈추기'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(c.studyState.running, isNull);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('타이머는 분류 없이도 재고, 오늘 집중 시간에 더해져요', (tester) async {
    setUpView(tester);
    var clock = now;
    final c = controllerWith(FakeHealthSource(), clock: () => clock);
    await tester.runAsync(() async {
      await c.study.addTask(title: '보고서 초안', day: today);
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel(RegExp('^지금 할 일, 보고서 초안')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('집중 중'), findsOneWidget);
    expect(c.studyState.running?.subjectId, isNull);

    clock = clock.add(const Duration(minutes: 25));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.bySemanticsLabel(RegExp('타이머 .*누르면 멈춰요')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(c.data.focusedMinutes, 25);

    await tester.tap(find.byTooltip('타이머'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('오늘 집중 25분, 목표 없음'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
