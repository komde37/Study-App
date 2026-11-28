import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/features/timer/long_timer_sheet.dart';

import '../support/fake_health_source.dart';

/// 타이머를 깜빡하고 안 끄면 3시간 뒤에 물어봐요.
void main() {
  final today = DateTime(2026, 11, 28);
  var now = DateTime(2026, 11, 28, 9);
  setUp(() => now = DateTime(2026, 11, 28, 9));

  group('멈춘 시각 바꾸기', () {
    final start = DateTime(2026, 11, 28, 23, 10);
    final later = DateTime(2026, 11, 29, 8);

    test('시작 뒤 처음 오는 그 시각으로 봐요(자정을 넘겨도)', () {
      expect(
        timerEndFrom(const TimeOfDay(hour: 23, minute: 50), start: start, now: later),
        DateTime(2026, 11, 28, 23, 50),
      );
      expect(
        timerEndFrom(const TimeOfDay(hour: 1, minute: 30), start: start, now: later),
        DateTime(2026, 11, 29, 1, 30),
      );
      // 시작 시각과 같으면 다음 날 그 시각이지만, 지금보다 뒤라 지금으로 맞춰요.
      expect(timerEndFrom(const TimeOfDay(hour: 23, minute: 10), start: start, now: later), later);
    });

    test('지금보다 뒤를 고르면 지금으로 맞춰요', () {
      expect(timerEndFrom(const TimeOfDay(hour: 9, minute: 0), start: start, now: later), later);
    });
  });

  group('컨트롤러', () {
    late HomeController c;
    late String lawId;

    setUp(() async {
      final db = memoryDb();
      addTearDown(db.close);
      c = controllerWith(FakeHealthSource(), clock: () => now, db: db);
      lawId = (await StudyRepository(db).addSubject(name: '행정법')).id;
      await c.refresh();
    });

    test('3시간이 지나야 묻고, 계속 재기로 답하면 3시간 뒤에 다시 물어요', () async {
      await c.startTimer(subjectId: lawId);
      now = DateTime(2026, 11, 28, 11, 59);
      expect(c.longRunningTimer, isNull);
      now = DateTime(2026, 11, 28, 12);
      expect(c.longRunningTimer, isNotNull);

      await c.keepTimer();
      expect(c.longRunningTimer, isNull);
      now = DateTime(2026, 11, 28, 14, 59);
      expect(c.longRunningTimer, isNull);
      now = DateTime(2026, 11, 28, 15);
      expect(c.longRunningTimer, isNotNull);

      // 앱을 다시 열어도 답한 시각을 기억해요.
      now = DateTime(2026, 11, 28, 14);
      await c.refresh();
      expect(c.longRunningTimer, isNull);
    });

    test('멈춘 시각을 고르면 그때까지만 기록해요', () async {
      await c.startTimer(subjectId: lawId);
      now = DateTime(2026, 11, 28, 13);
      await c.stopTimerAt(DateTime(2026, 11, 28, 10, 30));
      expect(c.studyState.running, isNull);
      expect(c.longRunningTimer, isNull);
      expect(c.data.studiedMinutes[lawId], 90);
    });

    test('새로 켠 타이머는 이전 답과 상관없이 3시간 뒤에 물어요', () async {
      await c.startTimer(subjectId: lawId);
      now = DateTime(2026, 11, 28, 12);
      await c.keepTimer();
      await c.stopTimer();
      await c.startTimer(subjectId: lawId);
      now = DateTime(2026, 11, 28, 15);
      expect(c.longRunningTimer, isNotNull);
    });
  });

  group('화면', () {
    Future<HomeController> openWithTimer(WidgetTester tester, {required DateTime openAt}) async {
      tester.view.physicalSize = const Size(360, 740) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final db = memoryDb();
      addTearDown(db.close);
      final c = controllerWith(FakeHealthSource(), clock: () => now, db: db);
      await tester.runAsync(() async {
        final repo = StudyRepository(db);
        final law = await repo.addSubject(name: '행정법');
        await repo.addTask(subjectId: law.id, title: '판례 읽기', day: today);
        await repo.startTimer(subjectId: law.id, now: DateTime(2026, 11, 28, 9));
        now = openAt;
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

    testWidgets('앱을 열 때 3시간 넘게 켜져 있으면 묻고, 멈춘 시각을 고르면 그때까지만 남아요', (tester) async {
      final c = await openWithTimer(tester, openAt: DateTime(2026, 11, 28, 13, 20));
      expect(find.text('타이머가 오래 켜져 있어요'), findsOneWidget);
      expect(find.text('행정법, 9:00부터 4시간 20분째 재고 있어요.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('멈춘 시각 고르기'));
      await tester.pumpAndSettle();
      expect(find.text('멈춘 시각'), findsOneWidget);
      // 처음 보여 주는 시각은 시작 1시간 뒤(10:00)예요.
      await tester.tap(find.text('확인'));
      await settle(tester);
      expect(c.studyState.running, isNull);
      expect(c.data.studiedMinutes.values.single, 60);
      expect(find.text('타이머가 오래 켜져 있어요'), findsNothing);
    });

    testWidgets('계속 재기를 고르면 닫히고 1분마다 다시 묻지 않아요', (tester) async {
      final c = await openWithTimer(tester, openAt: DateTime(2026, 11, 28, 12, 5));
      expect(find.text('타이머가 오래 켜져 있어요'), findsOneWidget);
      await tester.tap(find.text('계속 재기'));
      await settle(tester);
      expect(find.text('타이머가 오래 켜져 있어요'), findsNothing);
      expect(c.studyState.running, isNotNull);

      now = DateTime(2026, 11, 28, 12, 30);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('타이머가 오래 켜져 있어요'), findsNothing);
    });

    testWidgets('창의 버튼은 휴대폰 아래 탐색 막대에 가리지 않아요', (tester) async {
      tester.view.viewPadding = const FakeViewPadding(bottom: 48 * 3);
      tester.view.padding = const FakeViewPadding(bottom: 48 * 3);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      await openWithTimer(tester, openAt: DateTime(2026, 11, 28, 12, 5));
      final bottom = tester.getBottomLeft(find.text('계속 재기')).dy;
      expect(bottom, lessThan(740 - 48));
    });

    testWidgets('켜 둔 채 3시간이 지나면 그때 물어요', (tester) async {
      await openWithTimer(tester, openAt: DateTime(2026, 11, 28, 11));
      expect(find.text('타이머가 오래 켜져 있어요'), findsNothing);
      now = DateTime(2026, 11, 28, 12);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('타이머가 오래 켜져 있어요'), findsOneWidget);

      await tester.tap(find.text('지금 멈추기'));
      await settle(tester);
      expect(find.text('타이머가 오래 켜져 있어요'), findsNothing);
    });
  });
}
