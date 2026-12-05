import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

/// 실제 앱 흐름: 처음 설정 → 할 일 추가 → 타이머 → 과목 링.
void main() {
  var now = DateTime(2026, 11, 28, 14, 10);

  Future<void> setUpView(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  setUp(() => now = DateTime(2026, 11, 28, 14, 10));

  testWidgets('처음 열면 시험과 과목을 고르고, 고른 과목이 타이머 탭에 타일로 생겨요', (tester) async {
    await setUpView(tester);
    final c = controllerWith(FakeHealthSource(), clock: () => now);
    await tester.runAsync(c.refresh);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    expect(find.text('시험 준비를\n시작해요'), findsOneWidget);
    await tester.tap(find.text('국어'));
    await tester.tap(find.text('영어'));
    await tester.pump();
    await tester.ensureVisible(find.text('시작하기'));
    await tester.tap(find.text('시작하기'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(c.needsSetup, isFalse);
    expect(find.bySemanticsLabel('지금 할 일 없음, 오늘 할 일을 추가해요'), findsOneWidget);
    expect(find.text('시험 날짜'), findsOneWidget);
    // 과목별 진행 링은 홈이 아니라 타이머 탭에 있어요(확정 시안).
    await tester.tap(find.byTooltip('타이머'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^국어 오늘 0%')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^영어 오늘 0%')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('할 일을 추가하고, 지금 할 일을 눌러 타이머를 재면 과목 링이 올라가요', (tester) async {
    await setUpView(tester);
    final c = controllerWith(FakeHealthSource(), clock: () => now);
    await tester.runAsync(() async {
      await c.finishSetup(
        exam: ExamInfo(name: '9급', date: DateTime(2027, 3, 20)),
        subjectNames: ['행정법'],
      );
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('D-112'), findsOneWidget);

    // 오늘 일정의 +로 할 일 추가.
    await tester.tap(find.bySemanticsLabel('할 일 추가'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '기출 2회독');
    await tester.pump();
    await tester.tap(find.text('저장'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('기출 2회독'), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, 행정법, 기출 2회독')), findsOneWidget);

    // 지금 할 일을 누르면 타이머 시작.
    await tester.tap(find.bySemanticsLabel(RegExp('^지금 할 일, 행정법')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('공부 중'), findsOneWidget);
    expect(c.studyState.running?.taskId, isNotNull);

    // 30분 뒤 멈추면 하루 목표 60분 중 50%.
    now = now.add(const Duration(minutes: 30));
    await tester.pump(const Duration(seconds: 1));
    // 시계는 자리마다 따로 굴러가서, 글자 하나가 아니라 화면 읽기 문구로 확인해요.
    expect(find.bySemanticsLabel(RegExp('타이머 30:00, 누르면 멈춰요')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('타이머 .*누르면 멈춰요')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('공부 중'), findsNothing);
    await tester.tap(find.byTooltip('타이머'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^행정법 오늘 50%')), findsOneWidget);
    expect(c.data.weekProgress[5], 0.5); // 토요일
    expect(tester.takeException(), isNull);
  });

  testWidgets('할 일을 체크하면 저장돼서 다시 열어도 남아요', (tester) async {
    await setUpView(tester);
    final db = memoryDb();
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db);
    await tester.runAsync(() async {
      await c.finishSetup(subjectNames: ['영어']);
      final subjectId = c.studyState.subjects.single.id;
      await c.study.addTask(subjectId: subjectId, title: '단어 Day 23', day: DateTime(2026, 11, 28));
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('0/1'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('단어 Day 23 완료'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);

    final again = controllerWith(FakeHealthSource(), clock: () => now, db: db);
    await tester.runAsync(again.refresh);
    expect(again.data.tasks.single.done, isTrue);
  });
}
