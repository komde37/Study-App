import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/design/tokens.dart';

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

  testWidgets('설정 탭: 분류 추가는 분류가 몇 개든 "분류" 이름 옆 같은 자리에 있어요', (tester) async {
    setUpView(tester);
    final c = controllerWith(FakeHealthSource(), clock: () => now);
    await tester.runAsync(c.refresh);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();

    double addY() => tester.getCenter(find.bySemanticsLabel('분류 추가')).dy;
    final labelY = tester.getCenter(find.text('분류')).dy;
    expect((addY() - labelY).abs(), lessThan(12), reason: '분류 이름과 한 줄');
    expect(find.text('아직 분류가 없어요. 할 일을 나눠 보고 싶을 때 추가해요.'), findsOneWidget);
    final first = addY();

    // 넷째 분류를 더해 한 줄이 꽉 차도 추가 버튼은 움직이지 않아요(새 줄로 밀려나지 않아요).
    for (final name in ['업무', '운동', '가족', '취미']) {
      await tester.tap(find.bySemanticsLabel('분류 추가'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), name);
      await tester.pump();
      await tester.tap(find.text('저장'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(addY(), first, reason: '$name 추가 뒤');
    }
    expect(c.data.subjects.length, 4);
    expect(find.text('아직 분류가 없어요. 할 일을 나눠 보고 싶을 때 추가해요.'), findsNothing);
    // 분류 칸은 첫 줄에 넷이 다 들어가요.
    final ys = {
      for (final n in ['업무', '운동', '가족', '취미']) tester.getCenter(find.bySemanticsLabel('$n, 고치기')).dy,
    };
    expect(ys.length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('설정 탭: 포인트 색은 색 원과 이름이 나란한 얇은 한 줄이에요', (tester) async {
    setUpView(tester);
    final c = controllerWith(FakeHealthSource(), clock: () => now);
    await tester.runAsync(c.refresh);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();

    final rects = [
      for (final n in ['파랑', '빨강', '보라']) tester.getRect(find.bySemanticsLabel('포인트 색 $n')),
    ];
    for (final r in rects) {
      expect(r.height, inInclusiveRange(44, 52), reason: '누르기 쉬운 높이(44 이상)에서 얇게');
      expect(r.width, greaterThan(r.height * 1.6), reason: '가로로 긴 칸');
      expect(r.center.dy, rects.first.center.dy, reason: '한 줄');
    }
    // 이름은 색 원 오른쪽에 있어요.
    final circleRow = tester.getRect(find.text('빨강'));
    expect(circleRow.center.dy, closeTo(rects[1].center.dy, 2));

    await tester.tap(find.bySemanticsLabel('포인트 색 보라'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(c.data.accent, AccentColor.purple);
    expect(tester.getSemantics(find.bySemanticsLabel('포인트 색 보라')).flagsCollection.isSelected, Tristate.isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('설정 탭: 좁은 폰(344) · 큰 글씨(1.3배)에서도 하루 집중 목표 안내가 중간에 잘리지 않아요', (tester) async {
    tester.view.physicalSize = const Size(344, 740) * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = controllerWith(FakeHealthSource(), clock: () => now);
    await tester.runAsync(c.refresh);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();

    final note = tester.renderObject<RenderParagraph>(find.text('정하지 않아도 돼요. 분류마다 정하면 더해져요'));
    expect(note.didExceedMaxLines, isFalse);
    expect(note.size.height + 0.5, greaterThanOrEqualTo(note.getMaxIntrinsicHeight(note.size.width)));
  });
}
