import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/design/motion.dart';
import 'package:study_planner/design/tokens.dart';
import 'package:study_planner/features/home/home_screen.dart';
import 'package:study_planner/features/home/widgets/app_tab_bar.dart';

import '../support/fake_health_source.dart';

/// 움직임: 두 OS에서 같은 동작이 같은 순서로 일어나는지, 그리고 OS마다 달라야 하는 것만 다른지 봐요.
void main() {
  final today = DateTime(2026, 11, 28);
  var now = DateTime(2026, 11, 28, 14, 10);
  setUp(() => now = DateTime(2026, 11, 28, 14, 10));

  void setUpView(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// 오늘 16시 "기출 2회독", 17시 "판례 정리"(둘 다 행정법).
  Future<HomeController> seed(WidgetTester tester) async {
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 645, hrv: 78)),
      clock: () => now,
      db: db,
    );
    await tester.runAsync(() async {
      final repo = StudyRepository(db);
      await repo.setExam('9급', DateTime(2027, 3, 20));
      final law = await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
      await repo.addSubject(name: '영어', dailyGoalMinutes: 60);
      await repo.addTask(subjectId: law.id, title: '기출 2회독', day: today, start: DateTime(2026, 11, 28, 16));
      await repo.addTask(subjectId: law.id, title: '판례 정리', day: today, start: DateTime(2026, 11, 28, 17));
      await c.refresh();
    });
    return c;
  }

  Future<void> open(WidgetTester tester, HomeController c) async {
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
  }

  /// 실제 화면처럼 한 프레임(16ms)씩 시간을 보내요. 한 번에 크게 넘기면 중간 모습을 볼 수 없어요.
  Future<void> frames(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  PageController pages(WidgetTester tester) => tester.widget<PageView>(find.byType(PageView)).controller!;

  testWidgets('지금 할 일 카드: 시작·완료·미루기가 처음부터 보이고, 완료하면 다음 할 일로 넘어가요', (tester) async {
    setUpView(tester);
    final c = await seed(tester);
    await open(tester, c);
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, 행정법, 기출 2회독')), findsOneWidget);
    // 펼치는 단계 없이 세 버튼이 한 줄에 같은 간격으로 있어요.
    final start = tester.getCenter(find.bySemanticsLabel('시작'));
    final done = tester.getCenter(find.bySemanticsLabel('완료'));
    final later = tester.getCenter(find.bySemanticsLabel('미루기'));
    expect(start.dy, done.dy);
    expect(later.dx - done.dx, closeTo(done.dx - start.dx, 0.5));
    // 엄지가 닿는 크기(48 이상).
    expect(tester.getSize(find.bySemanticsLabel('완료')).height, greaterThanOrEqualTo(48));

    await tester.tap(find.bySemanticsLabel('완료'));
    await settle(tester);
    expect(c.data.tasks.firstWhere((t) => t.title == '기출 2회독').done, isTrue);
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, 행정법, 판례 정리')), findsOneWidget);
    expect(find.bySemanticsLabel('완료'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('지금 할 일 카드: 미루기는 30분 뒤로, 시작은 타이머를 재요', (tester) async {
    setUpView(tester);
    final c = await seed(tester);
    await open(tester, c);

    // 원 아래 이름을 눌러도 돼요(누르는 영역이 원과 이름을 합친 곳 전체). 30분 뒤와 다음 날 빈 시간 중에 골라요.
    await tester.tap(find.text('미루기'));
    await tester.pumpAndSettle();
    expect(find.text('다음 날 빈 시간 · 내일 16:00'), findsOneWidget);
    await tester.tap(find.text('30분 뒤 · 16:30'));
    await settle(tester);
    expect(c.data.tasks.firstWhere((t) => t.title == '기출 2회독').start, DateTime(2026, 11, 28, 16, 30));
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, 행정법, 기출 2회독, 16:30 시작')), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('시작'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(c.studyState.running?.taskId, c.data.tasks.firstWhere((t) => t.title == '기출 2회독').id);
    expect(find.text('집중 중'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('타이머 .*누르면 멈춰요')));
    await settle(tester);
    expect(c.studyState.running, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('홈을 옆으로 밀면 손가락을 따라 캘린더로 넘어가요', (tester) async {
    setUpView(tester);
    final c = await seed(tester);
    await open(tester, c);

    final g = await tester.startGesture(const Offset(340, 420));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(-30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // 손을 떼기 전에도 페이지가 손가락만큼 와 있어요(탭 바 캡슐이 이 값을 따라가요).
    expect(pages(tester).page, inExclusiveRange(0.2, 0.6));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(-30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(pages(tester).page, 1);
    expect(find.text('오늘 시간표'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('탭 바를 좌우로 끌면 캡슐과 페이지가 함께 움직이고, 가까운 칸에 붙어요', (tester) async {
    setUpView(tester);
    final c = await seed(tester);
    await open(tester, c);

    final bar = tester.getRect(find.byType(AppTabBar));
    final slot = (bar.width - AppSpace.screenX * 2) / AppTab.values.length;
    final g = await tester.startGesture(tester.getCenter(find.byTooltip('홈')));
    await g.moveBy(const Offset(20, 0)); // 끌기로 알아보는 거리
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await g.moveBy(Offset(slot * 0.2, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(pages(tester).page, closeTo(2, 0.35));
    await g.up();
    await tester.pumpAndSettle();
    expect(pages(tester).page, 2);
    expect(find.text('분류 골라 시작하기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('스크롤해서 큰 제목이 지나가면 위에 유리 막대와 작은 제목이 떠요', (tester) async {
    // 내용이 화면보다 길어야 스크롤돼서 작은 폰 크기로 봐요.
    tester.view.physicalSize = const Size(360, 640) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final c = await seed(tester);
    await open(tester, c);
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();

    Finder small() => find.descendant(of: find.byType(GlassPanel), matching: find.text('설정'));
    expect(small(), findsNothing);
    await tester.drag(find.text('하루 집중 목표'), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(small(), findsOneWidget);
    final opacity = tester.widget<Opacity>(find.ancestor(of: small(), matching: find.byType(Opacity)).first);
    expect(opacity.opacity, 1);

    await tester.drag(find.text('하루 집중 목표'), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(small(), findsNothing);
  });

  testWidgets('시트가 올라오는 동안 뒤 화면이 살짝 작아지고, 닫으면 돌아와요', (tester) async {
    setUpView(tester);
    final c = await seed(tester);
    await open(tester, c);

    double scale() => tester
        .widget<Transform>(find.descendant(of: find.byType(SheetDepthEffect), matching: find.byType(Transform)).first)
        .transform
        .entry(0, 0);
    expect(scale(), 1);

    await tester.ensureVisible(find.bySemanticsLabel('할 일 추가'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('할 일 추가'));
    await frames(tester, 160);
    final mid = scale();
    expect(mid, inExclusiveRange(0.93, 1));
    await tester.pumpAndSettle();
    expect(scale(), closeTo(0.93, 0.001));

    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    expect(scale(), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('동작 줄이기를 켜면 기다림 없이 바로 바뀌어요', (tester) async {
    setUpView(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final c = await seed(tester);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pump();
    await tester.pump();

    // 첫 등장 애니메이션 없이 처음부터 다 보여요.
    final faded = tester
        .widgetList<FadeTransition>(find.descendant(of: find.byType(HomeScreen), matching: find.byType(FadeTransition)))
        .where((f) => f.opacity.value < 1);
    expect(faded, isEmpty);

    // 버튼은 처음부터 있어서 바로 누를 수 있어요.
    await tester.tap(find.bySemanticsLabel('완료'));
    await settle(tester);
    expect(c.data.tasks.firstWhere((t) => t.title == '기출 2회독').done, isTrue);
  });

  testWidgets('손대지 않고 20초가 지나면 장식 움직임이 쉬고(배터리), 만지면 다시 움직여요', (tester) async {
    Ambient.enabled = true;
    addTearDown(() {
      Ambient.enabled = false;
      Ambient.awake.value = true;
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: AmbientScope(
          child: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Pulse(color: Color(0xFF000000)),
                  Text('아무 곳'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await frames(tester, 300);

    double dot() => tester
        .widget<FadeTransition>(find.descendant(of: find.byType(Pulse), matching: find.byType(FadeTransition)))
        .opacity
        .value;
    expect(dot(), lessThan(1));
    expect(tester.binding.hasScheduledFrame, isTrue, reason: '깨어 있으면 점이 숨 쉬듯 계속 움직여요');

    await tester.pump(Ambient.restAfter);
    await frames(tester, 800);
    expect(Ambient.awake.value, isFalse);
    expect(dot(), 1, reason: '쉬는 동안에는 또렷하게 켜진 채 멈춰요');
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '쉬는 동안에는 화면을 다시 그리지 않아요');

    // 누르는 것만으로 깨어나요(아무 동작 없는 글씨).
    await tester.tap(find.text('아무 곳'));
    await frames(tester, 300);
    expect(Ambient.awake.value, isTrue);
    expect(dot(), lessThan(1));
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('안드로이드: 과목 고르기는 머티리얼 시트, 스크롤은 시스템 기본(늘어나는 끝)', (tester) async {
    setUpView(tester);
    final c = await seed(tester);
    await open(tester, c);
    expect(defaultTargetPlatform, TargetPlatform.android);

    final scroll = tester.state<ScrollableState>(
      find.descendant(of: find.byType(HomeScreen), matching: find.byType(Scrollable)).first,
    );
    expect(scroll.position.physics, isNot(isA<BouncingScrollPhysics>()));
    expect(scroll.position.physics.parent, isNot(isA<BouncingScrollPhysics>()));

    await tester.tap(find.text('오늘 일정'));
    await tester.pumpAndSettle();
    expect(find.text('분류별로 보기'), findsOneWidget);
    expect(find.text('취소'), findsNothing, reason: '안드로이드 시트는 바깥을 누르거나 뒤로 가기로 닫아요');
    await tester.tap(find.text('행정법').last);
    await tester.pumpAndSettle();
    expect(find.text('행정법 할 일'), findsOneWidget);
  });

  testWidgets('iOS: 과목 고르기는 iOS 액션 시트(따로 떨어진 취소), 스크롤은 고무줄처럼 튕겨요', (tester) async {
    setUpView(tester);
    final c = await seed(tester);
    await open(tester, c);

    final scroll = tester.state<ScrollableState>(
      find.descendant(of: find.byType(HomeScreen), matching: find.byType(Scrollable)).first,
    );
    expect(scroll.position.physics.parent, isA<BouncingScrollPhysics>());

    await tester.tap(find.text('오늘 일정'));
    await tester.pumpAndSettle();
    expect(find.text('분류별로 보기'), findsOneWidget);
    expect(find.text('취소'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.text('분류별로 보기'), findsNothing);
    expect(find.text('오늘 일정'), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
