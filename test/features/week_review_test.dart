import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

/// 주간 회고(3차): 금요일부터 캘린더 탭에서 이번 주를 돌아보고, 못 한 일을 하나씩
/// 다음 주로(날을 정하지 않은 다음 주 할 일) · 보류 · 제외로 정해요. 지난주에 못 한 일이 남아 있으면 그것도 정리해요.
///
/// 기준: 2026-12-04 금요일 19시(이번 주 월요일 11-30, 다음 주 월요일 12-07, 지난주 수요일 11-25).
void main() {
  final mon = DateTime(2026, 11, 30);
  final tue = DateTime(2026, 12, 1);
  final wed = DateTime(2026, 12, 2);
  final thu = DateTime(2026, 12, 3);
  final fri = DateTime(2026, 12, 4);
  final sat = DateTime(2026, 12, 5);
  final nextMon = DateTime(2026, 12, 7);
  late FakeReminders reminders;

  setUp(() => reminders = FakeReminders());

  Future<HomeController> open(WidgetTester tester, DateTime now) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(fri, sleepMinutes: 420, hrv: 60)),
      clock: () => now,
      db: db,
      reminders: reminders,
    );
    final repo = StudyRepository(db);
    await tester.runAsync(() async {
      final meeting = await repo.addTask(title: '회의 자료', day: mon, start: DateTime(2026, 11, 30, 10));
      await repo.setTaskDone(meeting, true);
      await repo.addTask(title: '보고서 초안', day: tue, start: DateTime(2026, 12, 1, 9));
      await repo.addTask(title: '장보기', day: wed);
      await repo.addTask(title: '헬스', day: thu);
      // 오늘 밤 일정이라 알림이 잡혀 있어요(다음 주로 옮기면 빠져요).
      await repo.addTask(title: '분기 계획', day: fri, start: DateTime(2026, 12, 4, 21));
      // 아직 오지 않은 날의 일은 못 한 일이 아니에요.
      await repo.addTask(title: '대청소', day: sat);
      await repo.addTask(title: '은행 서류', day: mon, state: TaskState.week);
      final call = await repo.addTask(title: '부모님께 전화', day: mon, state: TaskState.week);
      await repo.setTaskDone(call, true);
      // 지난주에 못 한 일.
      await repo.addTask(title: '세금 신고', day: DateTime(2026, 11, 25));
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('캘린더'));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pumpAndSettle();
  }

  Future<void> tapLabel(WidgetTester tester, Pattern label) async {
    final f = find.bySemanticsLabel(label).first;
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await settle(tester);
  }

  StudyTask byTitle(List<StudyTask> tasks, String title) => tasks.firstWhere((t) => t.title == title);

  testWidgets('금요일: 이번 주를 돌아보며 못 한 일을 다음 주로 · 보류 · 제외로 정하고 한 줄 남겨요', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await open(tester, DateTime(2026, 12, 4, 19));
    final plan = byTitle(c.data.tasks, '분기 계획');
    expect(reminders.scheduled.map((r) => r.taskId), contains(plan.id));

    await tapLabel(tester, '이번 주 돌아보기 · 한 일, 못 한 일, 한 줄');
    expect(find.text('이번 주 돌아보기'), findsOneWidget);
    // 한 일 2(회의 자료, 부모님께 전화), 못 한 일 5(토요일 대청소는 아직 아니에요).
    expect(find.text('할 일 7개 중 2개 완료'), findsOneWidget);
    expect(find.text('× 완료 · > 다음 주로 · < 보류 · – 제외'), findsOneWidget);
    expect(find.text('못 한 일 5'), findsOneWidget);
    expect(find.bySemanticsLabel('회의 자료, 완료, 월요일'), findsOneWidget);
    expect(find.bySemanticsLabel('은행 서류, 남음, 날 없이'), findsOneWidget);
    expect(find.text('대청소'), findsNothing);

    // 다음 주로(>): 다음 주의 날을 정하지 않은 할 일. 시각과 알림은 빠져요.
    await tapLabel(tester, '분기 계획 다음 주로');
    expect(find.bySemanticsLabel('분기 계획, 다음 주로, 다음 주 할 일로 옮겼어요'), findsOneWidget);
    final moved = byTitle(c.data.weekTasks, '분기 계획');
    expect((moved.onDay, moved.start, moved.state), (nextMon, null, TaskState.week));
    expect(reminders.scheduled.map((r) => r.taskId), isNot(contains(plan.id)));

    // 보류(<) · 제외(–). 제외는 되돌릴 수 있어요(목요일 그대로).
    await tapLabel(tester, '장보기 보류');
    expect(byTitle(c.data.held, '장보기').state, TaskState.held);
    await tapLabel(tester, '헬스 제외');
    expect(byTitle(c.data.dropped, '헬스').onDay, thu);
    await tapLabel(tester, '되돌리기');
    expect(byTitle(c.data.tasks, '헬스').state, TaskState.open);

    // 남은 것(보고서 초안, 헬스, 은행 서류)을 한 번에 다음 주로.
    await tapLabel(tester, '남은 3개 모두 다음 주 할 일로');
    expect(find.text('3개를 다음 주로 옮겼어요. 알림도 바꿨어요.'), findsOneWidget);
    expect(c.data.weekTasksOf(nextMon).map((t) => t.title).toSet(), {'분기 계획', '보고서 초안', '헬스', '은행 서류'});
    expect(c.data.tasks.map((t) => t.title).toSet(), {'회의 자료', '대청소'});

    await tester.enterText(find.byType(TextField), '수요일 출장으로 운동을 못 함');
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(c.data.weekReviewOn(mon)?.body, '수요일 출장으로 운동을 못 함');
    expect(find.bySemanticsLabel('주간 회고 · 수요일 출장으로 운동을 못 함'), findsOneWidget);
    // 하루 회고와는 따로예요.
    expect(c.data.reviewOn(mon), isNull);

    // 다음 주를 보면 옮긴 일이 다음 주 할 일에 있어요.
    await tapLabel(tester, '다음 주 보기');
    expect(find.text('다음 주 할 일 0/4'), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('지난주에 못 한 일이 남아 있으면 "지난주 돌아보기"로 정리해요', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await open(tester, DateTime(2026, 11, 30, 9));
    // 월요일 아침: 이번 주 돌아보기는 아직 없고, 지난주 못 한 일 정리만 보여요.
    expect(find.bySemanticsLabel('이번 주 돌아보기 · 한 일, 못 한 일, 한 줄'), findsNothing);
    await tapLabel(tester, '지난주 못 한 일 1개 · 돌아보기');
    expect(find.text('지난주 돌아보기'), findsOneWidget);
    expect(find.bySemanticsLabel('세금 신고, 남음, 수요일'), findsOneWidget);

    // 지난주에서 "다음 주로"는 이번 주 할 일이에요.
    await tapLabel(tester, '세금 신고 다음 주로');
    expect(byTitle(c.data.weekTasks, '세금 신고').onDay, mon);
    expect(c.data.lastWeekUndone, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('지난주 못 한 일 1개 · 돌아보기'), findsNothing);
    expect(find.bySemanticsLabel(RegExp(r'^세금 신고, 이번 주 할 일, 고치기$')), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('지난주 돌아보기에는 이번 주로 저절로 넘어온 날 없는 할 일이 다시 나오지 않아요(줄의 수와 같아요)', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await open(tester, DateTime(2026, 11, 30, 9));
    await tester.runAsync(() async {
      await c.study.addTask(title: '여권 갱신', day: DateTime(2026, 11, 23), state: TaskState.week);
      final done = await c.study.addTask(title: '이사 견적', day: DateTime(2026, 11, 23), state: TaskState.week);
      await c.study.setTaskDone(done, true);
      await c.refresh();
    });
    await tester.pumpAndSettle();
    // 못 한 것은 이번 주 할 일로 넘어와 있어요.
    expect(find.bySemanticsLabel(RegExp(r'^여권 갱신, 남음, 지난주에서 넘어옴')), findsOneWidget);
    await tapLabel(tester, '지난주 못 한 일 1개 · 돌아보기');
    expect(find.text('할 일 2개 중 1개 완료'), findsOneWidget);
    expect(find.bySemanticsLabel('세금 신고, 남음, 수요일'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^여권 갱신, 남음, 날 없이')), findsNothing);
    // 지난주에 한 일은 그대로 한 일에 나와요.
    expect(find.bySemanticsLabel(RegExp(r'^이사 견적, 완료')), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
