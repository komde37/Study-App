import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/health/health_source.dart';

import '../support/fake_health_source.dart';

/// 습관(해빗 트래커, 3차): 캘린더 탭에서 습관을 더하고 이번 주 요일 칸에 한 날을 표시해요.
///
/// 기준: 2026-12-02 수요일 19시(이번 주 월요일 11-30).
void main() {
  final mon = DateTime(2026, 11, 30);
  final wed = DateTime(2026, 12, 2);
  final thu = DateTime(2026, 12, 3);

  Future<HomeController> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(wed, sleepMinutes: 420, hrv: 60)),
      clock: () => DateTime(2026, 12, 2, 19),
      db: db,
    );
    await tester.runAsync(c.refresh);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('캘린더'));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pumpAndSettle();
  }

  Future<void> tapLabel(WidgetTester tester, Pattern label) async {
    final f = find.bySemanticsLabel(label).first;
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await settle(tester);
  }

  Future<void> addHabit(WidgetTester tester, String label, String name) async {
    await tapLabel(tester, label);
    expect(find.text('습관 더하기'), findsWidgets);
    await tester.enterText(find.byType(TextField), name);
    await tester.pump();
    await tester.tap(find.text('저장'));
    await settle(tester);
  }

  testWidgets('습관을 더하고, 요일 칸을 눌러 한 날을 표시 · 취소하고, 고치고 지워요', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await open(tester);
    // 아직 습관이 없으면 더하기 한 줄만 있어요.
    expect(find.text('습관'), findsNothing);
    await addHabit(tester, '습관 더하기 · 요일마다 한 날을 표시해요', '30분 걷기');
    expect(c.data.habits.single.body, '30분 걷기');
    expect(find.text('습관'), findsOneWidget);
    expect(find.text('0/7'), findsOneWidget);

    await tapLabel(tester, '30분 걷기 월요일, 안 함');
    await tapLabel(tester, '30분 걷기 수요일, 안 함');
    final walk = c.data.habits.single.id;
    expect([mon, wed].map((d) => c.data.habitDone(walk, d)), [true, true]);
    expect(find.bySemanticsLabel('30분 걷기 월요일, 함'), findsOneWidget);
    expect(find.text('2/7'), findsOneWidget);
    // 다시 누르면 취소돼요.
    await tapLabel(tester, '30분 걷기 수요일, 함');
    expect(c.data.habitDone(walk, wed), isFalse);
    // 아직 오지 않은 날은 누를 수 없어요.
    await tester.tap(find.bySemanticsLabel('30분 걷기 목요일, 아직 안 온 날'));
    await settle(tester);
    expect(c.data.habitDone(walk, thu), isFalse);

    // 둘째 습관은 상자 아래 "습관 더하기"로.
    await addHabit(tester, '습관 더하기', '물 마시기');
    expect(c.data.habits.map((h) => h.body), ['30분 걷기', '물 마시기']);

    // 이름을 누르면 고치거나 지워요.
    await tapLabel(tester, '30분 걷기, 습관, 이번 주 1일, 고치기');
    expect(find.text('습관 고치기'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '40분 걷기');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(c.data.habits.first.body, '40분 걷기');
    expect(c.data.habitDone(walk, mon), isTrue);

    // 지우기는 한 날 기록까지 지워서 두 번 눌러야 해요.
    await tapLabel(tester, '물 마시기, 습관, 이번 주 0일, 고치기');
    await tester.tap(find.text('지우기(한 날 기록도 함께)'));
    await settle(tester);
    expect(c.data.habits.map((h) => h.body), ['40분 걷기', '물 마시기']);
    await tester.tap(find.text('한 날 기록도 모두 지워져요. 한 번 더 누르면 지워요'));
    await settle(tester);
    expect(c.data.habits.map((h) => h.body), ['40분 걷기']);

    // 다음 주에는 습관 칸이 없어요(아직 오지 않은 주).
    await tapLabel(tester, '다음 주 보기');
    expect(find.text('습관'), findsNothing);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
