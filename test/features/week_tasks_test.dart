import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/domain/quick_capture.dart';

import '../support/fake_health_source.dart';

/// 이번 주 할 일(3차 E1): 날을 정하지 않은 일은 그 주의 목록에 적어 두고, 하거나 고른 날로 꺼내요.
/// 지난주까지 못 한 일은 이번 주 목록으로 넘어와요.
///
/// 기준: 2026-12-02 수요일 19시(이번 주 월요일 11-30, 다음 주 월요일 12-07).
void main() {
  final mon = DateTime(2026, 11, 30);
  final wed = DateTime(2026, 12, 2);
  final nextMon = DateTime(2026, 12, 7);
  final lastMon = DateTime(2026, 11, 23);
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
      // 지난주에 못 한 일은 넘어오고, 지난주에 끝낸 일은 안 보여요.
      await repo.addTask(title: '이력서 고치기', day: lastMon, state: TaskState.week);
      final done = await repo.addTask(title: '세탁소 들르기', day: lastMon, state: TaskState.week);
      await repo.setTaskDone(done, true);
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('캘린더'));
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

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
  }

  StudyTask weekTask(HomeController c, String title) => c.data.weekTasks.firstWhere((t) => t.title == title);

  testWidgets('캘린더 탭에서 이번 주 할 일을 적고, 체크하고, 오늘로 꺼내요', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await open(tester);
    expect(find.text('이번 주 할 일 0/1'), findsOneWidget);
    expect(find.bySemanticsLabel('이력서 고치기, 남음, 지난주에서 넘어옴, 완료로 표시'), findsOneWidget);
    expect(find.text('세탁소 들르기'), findsNothing);

    // "이번 주 할 일 더하기"는 "이번 주 "를 채운 빠르게 적기 창을 열어요.
    await tapLabel(tester, '이번 주 할 일 더하기');
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, '이번 주 ');
    await tester.enterText(field, '이번 주 은행 서류 내기');
    await tester.pump();
    expect(find.textContaining('이번 주 · 날짜 없이'), findsOneWidget);
    await tester.tap(find.text('적기'));
    await settle(tester);
    // 다음 줄도 "이번 주 "로 시작해요.
    expect(tester.widget<TextField>(field).controller!.text, '이번 주 ');
    await closeSheet(tester);

    final bank = weekTask(c, '은행 서류 내기');
    expect((bank.onDay, bank.start, bank.state), (mon, null, TaskState.week));
    // 날이 없어서 시간표 · 알림 · 지금 할 일에는 없어요.
    expect(c.data.tasks.where((t) => t.title == '은행 서류 내기'), isEmpty);
    expect(reminders.scheduled.map((r) => r.taskId), isNot(contains(bank.id)));
    expect(find.text('이번 주 할 일 0/2'), findsOneWidget);

    // 지난주에서 넘어온 일을 끝내면 이번 주 일로 완료돼요.
    await tapLabel(tester, '이력서 고치기, 남음, 지난주에서 넘어옴, 완료로 표시');
    final resume = weekTask(c, '이력서 고치기');
    expect((resume.done, resume.onDay), (true, mon));
    expect(find.text('이번 주 할 일 1/2'), findsOneWidget);
    expect(find.bySemanticsLabel('이력서 고치기, 완료, 완료 취소'), findsOneWidget);

    // 오늘로 꺼내면 시간 없이 오늘 할 일이 되고 이번 주 목록에서 빠져요.
    await tapLabel(tester, '은행 서류 내기, 오늘로 꺼내기');
    final out = c.data.tasks.firstWhere((t) => t.title == '은행 서류 내기');
    expect((out.onDay, out.start, out.state, out.movedFrom), (wed, null, TaskState.open, null));
    expect(c.data.weekTasks.map((t) => t.title), ['이력서 고치기']);
    expect(find.text('이번 주 할 일 1/1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('적기 창에서 종류를 일정으로 바꾸면 "이번 주"는 제목에 남고 오늘 일정이 돼요(그 주 월요일로 가지 않아요)', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await open(tester);
    await tapLabel(tester, '이번 주 할 일 더하기');
    final field = find.byType(TextField);
    await tester.enterText(field, '이번 주 회식');
    await tester.pump();
    expect(find.textContaining('이번 주 · 날짜 없이'), findsOneWidget);
    await tester.tap(find.text('○ 일정'));
    await tester.pump();
    expect(find.textContaining('날짜 없이'), findsNothing);
    expect(find.text('오늘 · 시간 없이 · 일정'), findsOneWidget);
    await tester.tap(find.text('적기'));
    await settle(tester);
    await closeSheet(tester);

    final dinner = c.data.notes.firstWhere((n) => n.body == '이번 주 회식');
    expect((dinner.kind, dinner.day), (NoteKind.event, wed));
    expect(c.data.weekTasks.where((t) => t.title.contains('회식')), isEmpty);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('이번 주 할 일을 고치며 시각을 정하면 그날 그 시각 할 일이 되고 알림도 잡혀요', (tester) async {
    final c = await open(tester);
    await tester.runAsync(() async {
      await c.saveCapture(parseCapture('이번 주 치과 예약 전화', today: wed), kind: CaptureKind.task);
    });
    await tester.pumpAndSettle();
    final dentist = weekTask(c, '치과 예약 전화');

    await tapLabel(tester, '치과 예약 전화, 이번 주 할 일, 고치기');
    expect(find.text('시각을 고르면 오늘 할 일이 돼요. 없음이면 날을 정하지 않은 채로 남아요.'), findsOneWidget);
    // 시각 없이 이름만 고치면 이번 주 할 일로 남아요.
    await tester.enterText(find.byType(TextField).first, '치과 예약 전화하기');
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(weekTask(c, '치과 예약 전화하기').state, TaskState.week);

    await tapLabel(tester, '치과 예약 전화하기, 이번 주 할 일, 고치기');
    await tester.tap(find.text('+1시간'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('저장'));
    await settle(tester);
    final timed = c.data.tasks.firstWhere((t) => t.id == dentist.id);
    expect((timed.onDay, timed.start, timed.state), (wed, DateTime(2026, 12, 2, 20), TaskState.open));
    expect(c.data.weekTasks.where((t) => t.id == dentist.id), isEmpty);
    expect(reminders.scheduled.map((r) => r.taskId), contains(dentist.id));
    expect(tester.takeException(), isNull);
  });

  testWidgets('다음 주로 넘기면 다음 주 할 일을 따로 적어요', (tester) async {
    final c = await open(tester);
    await tapLabel(tester, '다음 주 보기');
    expect(find.text('다음 주 할 일'), findsOneWidget);
    expect(find.text('이력서 고치기'), findsNothing);

    await tapLabel(tester, '다음 주 할 일 더하기');
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, '다음 주 ');
    await tester.enterText(field, '다음 주 여행 짐 싸기');
    await tester.pump();
    expect(find.textContaining('다음 주 · 날짜 없이'), findsOneWidget);
    await tester.tap(find.text('적기'));
    await settle(tester);
    await closeSheet(tester);

    final pack = weekTask(c, '여행 짐 싸기');
    expect((pack.onDay, pack.state), (nextMon, TaskState.week));
    expect(find.text('다음 주 할 일 0/1'), findsOneWidget);
    // 다음 주 월요일이 골라져 있어서 꺼내면 그날로 가요.
    await tapLabel(tester, '여행 짐 싸기, 12월 7일로 꺼내기');
    expect(c.data.tasks.firstWhere((t) => t.title == '여행 짐 싸기').onDay, nextMon);
    expect(tester.takeException(), isNull);
  });
}
