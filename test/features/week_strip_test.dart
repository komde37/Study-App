import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/design/widgets/progress_ring.dart';
import 'package:study_planner/features/home/widgets/week_strip.dart';

/// 날짜 줄: 요일, 달이 바뀌는 날, 오늘, 할 일 수가 한눈에 보이고 화면 읽기 프로그램에도 읽혀요.
void main() {
  Future<void> pump(WidgetTester tester, {int selected = 0, ValueChanged<int>? onSelect}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeekStrip(
            weekStart: DateTime(2026, 11, 30),
            today: DateTime(2026, 11, 30),
            counts: const [DayCount(1, 4), DayCount(0, 2), DayCount.none(), DayCount(6, 6), DayCount(2, 9)],
            selectedIndex: selected,
            accent: Colors.blue,
            onSelect: onSelect ?? (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('요일 글자가 보이고, 1일에는 요일 대신 달이 보여요', (tester) async {
    await pump(tester);
    for (final name in ['월', '수', '목', '금', '토', '일']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('화'), findsNothing);
    expect(find.text('12월'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('화면 읽기 프로그램은 날짜, 오늘, 할 일 수를 읽어요', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    expect(find.bySemanticsLabel('11월 30일 월요일, 오늘, 할 일 4개 중 1개 완료'), findsOneWidget);
    expect(find.bySemanticsLabel('12월 2일 수요일, 할 일 없음'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('날짜 링은 그날 할 일 완료율이에요(공부 시간이 아니에요)', (tester) async {
    await pump(tester);
    final rings = tester.widgetList<ProgressRing>(find.byType(ProgressRing)).map((r) => r.value).toList();
    expect(rings.take(5), [0.25, 0.0, 0.0, 1.0, closeTo(2 / 9, 1e-9)]);
    expect(rings.skip(5), [0.0, 0.0]);
  });

  testWidgets('날짜를 누르면 그 날을 골라요', (tester) async {
    int? picked;
    await pump(tester, onSelect: (i) => picked = i);
    await tester.tap(find.text('3'));
    expect(picked, 3);
  });

  testWidgets('좁은 화면과 큰 글씨에서도 넘치지 않아요', (tester) async {
    tester.view.physicalSize = const Size(320, 600) * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(WeekStrip)).height, WeekStrip.height);
  });
}
