import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

/// 불렛저널 옮기기(3차): 저녁 회고에서 못 한 일을 하나씩 다음 날로(>) · 보류(<) · 제외(–)로 정해요.
/// 보류한 일은 캘린더 탭 보류함에서 고른 날로 꺼내요.
///
/// 기준: 2026-12-02 수요일 19시.
void main() {
  final wed = DateTime(2026, 12, 2);
  final thu = DateTime(2026, 12, 3);
  late FakeReminders reminders;

  setUp(() => reminders = FakeReminders());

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
      reminders: reminders,
    );
    final repo = StudyRepository(db);
    await tester.runAsync(() async {
      await repo.addTask(title: '보고서 초안', day: wed, start: DateTime(2026, 12, 2, 9));
      await repo.addTask(title: '장보기', day: wed);
      await repo.addTask(title: '안 읽은 메일 정리', day: wed, start: DateTime(2026, 12, 2, 21));
      final done = await repo.addTask(title: '회의 자료', day: wed, start: DateTime(2026, 12, 2, 10));
      await repo.setTaskDone(done, true);
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  Future<void> tapLabel(WidgetTester tester, Pattern label) async {
    final f = find.bySemanticsLabel(label).first;
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await settle(tester);
  }

  Iterable<String?> remindedTasks() => reminders.scheduled.map((r) => r.taskId);

  testWidgets('회고: 못 한 일을 하나씩 다음 날로 · 보류 · 제외로 정하고, 보류함에서 꺼내요', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await open(tester);
    final mail = c.data.tasks.firstWhere((t) => t.title == '안 읽은 메일 정리');
    expect(remindedTasks(), contains(mail.id));

    await tapLabel(tester, '오늘 돌아보기 · 한 일, 못 한 일, 한 줄');
    expect(find.text('× 완료 · > 다음 날로 · < 보류 · – 제외'), findsOneWidget);
    expect(find.bySemanticsLabel('회의 자료, 완료'), findsOneWidget);
    expect(find.text('못 한 일 3'), findsOneWidget);
    expect(find.text('못 한 일 모두 다음 날 빈 시간으로'), findsOneWidget);

    // 다음 날로(>): 고정 약속과 다른 할 일을 피해 목요일 빈 시간으로.
    await tapLabel(tester, '보고서 초안 다음 날로');
    expect(find.bySemanticsLabel(RegExp(r'^보고서 초안, 다음 날로, 목요일 \d\d:\d\d로 옮겼어요$')), findsOneWidget);
    expect(c.data.tasks.firstWhere((t) => t.title == '보고서 초안').onDay, thu);
    expect(find.text('남은 2개 모두 다음 날 빈 시간으로'), findsOneWidget);

    // 보류(<): 시간표에서 빠지고 보류함으로.
    await tapLabel(tester, '장보기 보류');
    expect(find.bySemanticsLabel('장보기, 보류, 보류함에 넣었어요'), findsOneWidget);
    expect(c.data.held.single.title, '장보기');
    expect(c.data.tasks.where((t) => t.title == '장보기'), isEmpty);

    // 제외(–): 지우지 않고 줄 그어 남아요. 알림도 빠져요. 잘못 눌렀으면 되돌려요.
    await tapLabel(tester, '안 읽은 메일 정리 제외');
    expect(c.data.dropped.single.title, '안 읽은 메일 정리');
    expect(remindedTasks(), isNot(contains(mail.id)));
    expect(find.textContaining('모두 다음 날 빈 시간으로'), findsNothing);
    await tapLabel(tester, '되돌리기');
    expect(c.data.dropped, isEmpty);
    expect(remindedTasks(), contains(mail.id));
    expect(find.bySemanticsLabel('안 읽은 메일 정리 제외'), findsOneWidget);
    await tapLabel(tester, '안 읽은 메일 정리 제외');
    expect(c.data.dropped.single.title, '안 읽은 메일 정리');

    // 다시 열면 제외한 일은 "제외한 일"에 줄 그어 남아 있어요.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapLabel(tester, '오늘 돌아보기 · 한 일, 못 한 일, 한 줄');
    expect(find.text('못 한 일 0'), findsOneWidget);
    expect(find.text('제외한 일 1'), findsOneWidget);
    expect(find.bySemanticsLabel('안 읽은 메일 정리, 제외'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // 캘린더 탭 보류함에서 오늘로 꺼내요(시간은 비어 있어요).
    await tester.tap(find.byTooltip('캘린더'));
    await tester.pumpAndSettle();
    expect(find.text('보류함 1'), findsOneWidget);
    await tapLabel(tester, '장보기, 오늘로 꺼내기');
    expect(c.data.held, isEmpty);
    final back = c.data.tasks.firstWhere((t) => t.title == '장보기');
    expect((back.onDay, back.start, back.state), (wed, null, TaskState.open));
    expect(find.text('보류함 1'), findsNothing);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('보류함에서 다른 날을 고르면 그날로 꺼내고, 처음 날을 기억해요', (tester) async {
    final c = await open(tester);
    await tester.runAsync(() => c.holdTask(c.data.tasks.firstWhere((t) => t.title == '장보기').id));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('캘린더'));
    await tester.pumpAndSettle();
    // 날짜 줄에서 금요일을 골라요.
    await tester.tap(find.bySemanticsLabel(RegExp('^12월 4일 금요일')).first);
    await tester.pumpAndSettle();
    await tapLabel(tester, '장보기, 12월 4일로 꺼내기');
    final back = c.data.tasks.firstWhere((t) => t.title == '장보기');
    expect((back.onDay, back.movedFrom), (DateTime(2026, 12, 4), wed));
    expect(tester.takeException(), isNull);
  });

  testWidgets('보류함 할 일을 고치며 시각을 정하면 고른 날 그 시각으로 꺼내고 알림도 잡혀요', (tester) async {
    final c = await open(tester);
    final shopping = c.data.tasks.firstWhere((t) => t.title == '장보기');
    await tester.runAsync(() => c.holdTask(shopping.id));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('캘린더'));
    await tester.pumpAndSettle();

    // 시각 없이 이름만 고치면 보류함에 남아요.
    await tapLabel(tester, '장보기, 보류, 고치기');
    expect(find.text('시각을 고르면 오늘 할 일이 돼요. 없음이면 보류함에 남아요.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '장보기(우유)');
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(c.data.held.single.title, '장보기(우유)');

    await tapLabel(tester, '장보기(우유), 보류, 고치기');
    await tester.tap(find.text('+1시간'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(c.data.held, isEmpty);
    final back = c.data.tasks.firstWhere((t) => t.id == shopping.id);
    expect((back.onDay, back.start, back.state), (wed, DateTime(2026, 12, 2, 20), TaskState.open));
    expect(remindedTasks(), contains(shopping.id));
    expect(tester.takeException(), isNull);
  });
}
