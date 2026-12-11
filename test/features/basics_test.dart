import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/design/widgets/sheet.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

/// 개발 메모의 기본 기능(체크한 것): 빠른 기록, 남은 일 다시 배치, 연기(다음 날 빈 시간), 하루 회고, 주간 기록.
///
/// 기준: 2026-12-02 수요일. 목요일 15~17시에 학원(휴대폰 캘린더, 고정 약속)이 있어요.
void main() {
  final wed = DateTime(2026, 12, 2);
  final thu = DateTime(2026, 12, 3);
  late DateTime now;
  late FakeReminders reminders;

  setUp(() {
    now = DateTime(2026, 12, 2, 14, 10);
    reminders = FakeReminders();
  });

  void setUpView(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// 오늘 9시 "기출 2회독"(밀림), 16시 "판례 정리"(둘 다 행정법).
  Future<(HomeController, StudyRepository)> seed(WidgetTester tester) async {
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(wed, sleepMinutes: 420, hrv: 60)),
      clock: () => now,
      db: db,
      reminders: reminders,
      calendar: FakeCalendarSource(
        events: [
          CalendarEvent(id: 'academy', title: '학원', start: DateTime(2026, 12, 3, 15), end: DateTime(2026, 12, 3, 17)),
        ],
      ),
    );
    final repo = StudyRepository(db);
    await tester.runAsync(() async {
      await repo.setExam('9급', DateTime(2027, 3, 20));
      final law = await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
      await repo.addSubject(name: '영어', dailyGoalMinutes: 60);
      await repo.addTask(subjectId: law.id, title: '기출 2회독', day: wed, start: DateTime(2026, 12, 2, 9));
      await repo.addTask(subjectId: law.id, title: '판례 정리', day: wed, start: DateTime(2026, 12, 2, 16));
      await c.refresh();
    });
    return (c, repo);
  }

  Future<void> open(WidgetTester tester, HomeController c) async {
    setUpView(tester);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
  }

  /// 저장(데이터베이스)이 끝나게 진짜 시간을 조금 보내요.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  StudyTask task(HomeController c, String title) => c.data.tasks.firstWhere((t) => t.title == title);

  Future<void> tapLabel(WidgetTester tester, Pattern label) async {
    final f = find.bySemanticsLabel(label).first;
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('연기: 다음 날, 고정 약속을 피한 가장 가까운 빈 시간으로 옮기고 알림도 옮겨요. 되돌릴 수 있어요', (tester) async {
    final (c, _) = await seed(tester);
    await open(tester, c);
    expect(reminders.scheduled.map((r) => (r.title, r.at)), [('판례 정리', DateTime(2026, 12, 2, 16))]);

    await tester.tap(find.text('미루기'));
    await tester.pumpAndSettle();
    // 목요일 16시는 학원(15~17시)이라, 가장 가까운 빈 시간 17시로.
    expect(find.text('30분 뒤 · 16:30'), findsOneWidget);
    await tester.tap(find.text('다음 날 빈 시간 · 내일 17:00'));
    await settle(tester);

    final moved = task(c, '판례 정리');
    expect((moved.onDay, moved.start, moved.movedFrom), (thu, DateTime(2026, 12, 3, 17), wed));
    expect(reminders.scheduled.map((r) => (r.title, r.at)), [('판례 정리', DateTime(2026, 12, 3, 17))]);
    expect(find.text('옮겼어요: 내일 17:00. 알림도 바꿨어요.'), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await settle(tester);
    final back = task(c, '판례 정리');
    expect((back.onDay, back.start, back.movedFrom), (wed, DateTime(2026, 12, 2, 16), null));
    expect(reminders.scheduled.map((r) => (r.title, r.at)), [('판례 정리', DateTime(2026, 12, 2, 16))]);
  });

  testWidgets('시간 없는 할 일의 연기는 다음 날로만 옮기고, 바뀐 알림이 없으면 알림 이야기를 하지 않아요', (tester) async {
    final (c, repo) = await seed(tester);
    await tester.runAsync(() async {
      for (final t in c.data.tasks) {
        await repo.setTaskDone(t.id, true);
      }
      await repo.addTask(subjectId: c.data.subjects.first.id, title: '단어 50개', day: wed);
      await c.refresh();
    });
    await open(tester, c);

    await tester.tap(find.text('미루기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('30분 뒤'), findsNothing);
    await tester.tap(find.text('다음 날 빈 시간 · 내일 · 시간 없이'));
    await settle(tester);

    final moved = task(c, '단어 50개');
    expect((moved.onDay, moved.start, moved.movedFrom), (thu, null, wed));
    expect(find.text('옮겼어요: 내일 · 시간 없이.'), findsOneWidget);
  });

  testWidgets('남은 일 다시 배치: 밀린 할 일을 지금 이후 빈 시간에(다른 할 일과 안 겹치게), 되돌리기도 돼요', (tester) async {
    final (c, _) = await seed(tester);
    await open(tester, c);

    await tapLabel(tester, '밀린 할 일 1개 · 빈 시간에 다시 놓기');
    await settle(tester);
    // 14:10 다음 30분 칸 14:30, 16시 "판례 정리"와 안 겹쳐요.
    expect(task(c, '기출 2회독').start, DateTime(2026, 12, 2, 14, 30));
    expect(find.text('1개를 오늘 빈 시간에 다시 놓았어요'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^밀린 할 일')), findsNothing);
    expect(reminders.scheduled.map((r) => (r.title, r.at)), [
      ('기출 2회독', DateTime(2026, 12, 2, 14, 30)),
      ('판례 정리', DateTime(2026, 12, 2, 16)),
    ]);

    await tester.tap(find.text('되돌리기'));
    await settle(tester);
    expect(task(c, '기출 2회독').start, DateTime(2026, 12, 2, 9));
  });

  testWidgets('빠르게 적기: 입력창 하나로 일정·생각을 적고, 적은 일정은 연기할 때 피해요', (tester) async {
    final (c, _) = await seed(tester);
    await open(tester, c);

    await tapLabel(tester, RegExp('^빠르게 적기'));
    await tester.enterText(find.byType(TextField), '○ 내일 오후 5시~6시 스터디');
    await tester.pump();
    expect(find.text('내일 17:00–18:00 · 일정'), findsOneWidget);
    await tester.tap(find.text('적기'));
    await settle(tester);
    expect(find.textContaining('적었어요(1)'), findsOneWidget);

    // 입력창은 비고 창은 그대로라 바로 다음 줄을 적어요.
    await tester.enterText(find.byType(TextField), '! 저녁엔 단어가 잘 외워짐');
    await tester.pump();
    expect(find.text('오늘 · 생각'), findsOneWidget);
    await tester.tap(find.text('적기'));
    await settle(tester);
    // 기호로 바꾼 종류(생각)는 다음 줄에도 이어져서, 할 일로 돌아가려면 고르면 돼요.
    expect(tester.widget<PillChoice>(find.widgetWithText(PillChoice, '! 생각')).selected, isTrue);
    await tester.tap(find.text('• 할 일'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '내일 9시 영어 단어');
    await tester.pump();
    expect(find.text('내일 09:00 · 영어 할 일'), findsOneWidget);
    await tester.tap(find.text('적기'));
    await settle(tester);
    expect(find.textContaining('적었어요(3)'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    final notes = c.data.notes;
    expect(notes.map((n) => (n.kind, n.day, n.body, n.start, n.end)), [
      (NoteKind.event, thu, '스터디', DateTime(2026, 12, 3, 17), DateTime(2026, 12, 3, 18)),
      (NoteKind.idea, wed, '저녁엔 단어가 잘 외워짐', null, null),
    ]);
    final words = task(c, '영어 단어');
    expect(
      (words.onDay, words.start, c.data.subjects.firstWhere((s) => s.id == words.subjectId).name),
      (thu, DateTime(2026, 12, 3, 9), '영어'),
    );
    expect(find.bySemanticsLabel('생각 저녁엔 단어가 잘 외워짐'), findsOneWidget);

    // 목요일: 학원 15~17시, 스터디 17~18시 → 판례 정리(16시)는 가장 가까운 빈 시간 14시로.
    await tester.tap(find.text('미루기'));
    await tester.pumpAndSettle();
    expect(find.text('다음 날 빈 시간 · 내일 14:00'), findsOneWidget);
  });

  testWidgets('빠르게 적기: 메모로 길게 적고 할 일로 바꾸면 60자까지라고 알려 주고 적지 않아요(그대로 두면 저장이 실패해요)', (tester) async {
    final (c, _) = await seed(tester);
    await open(tester, c);
    await tapLabel(tester, RegExp('^빠르게 적기'));
    await tester.tap(find.text('– 메모'));
    await tester.pump();
    final long = '가' * 80;
    await tester.enterText(find.byType(TextField), long);
    await tester.pump();
    expect(find.text('오늘 · 메모'), findsOneWidget);

    await tester.tap(find.text('• 할 일'));
    await tester.pump();
    expect(find.text('할 일은 60자까지예요 · 지금 80자'), findsOneWidget);
    expect(tester.widget<AppButton>(find.widgetWithText(AppButton, '적기')).onPressed, isNull);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.textContaining('적었어요'), findsNothing);

    // 메모로 돌리면 그대로 적어요.
    await tester.tap(find.text('– 메모'));
    await tester.pump();
    await tester.tap(find.text('적기'));
    await settle(tester);
    expect(find.textContaining('적었어요(1)'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(c.data.tasks.map((t) => t.title), ['기출 2회독', '판례 정리']);
    expect(c.data.notes.single.body, long);
    expect(tester.takeException(), isNull);
  });

  testWidgets('앱에서 적은 일정은 시간표에서 눌러 고치고 지울 수 있어요(휴대폰 캘린더 일정은 그대로)', (tester) async {
    final (c, repo) = await seed(tester);
    await tester.runAsync(() async {
      await repo.addNote(
        kind: NoteKind.event,
        day: wed,
        body: '스터디 모임',
        start: DateTime(2026, 12, 2, 20),
        end: DateTime(2026, 12, 2, 21),
      );
      await c.refresh();
    });
    await open(tester, c);

    await tapLabel(tester, '내 일정 스터디 모임, 20:00부터 21:00까지');
    expect(find.text('일정 고치기'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '스터디 모임(온라인)');
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(c.data.notes.single.body, '스터디 모임(온라인)');

    await tapLabel(tester, '내 일정 스터디 모임(온라인), 20:00부터 21:00까지');
    final delete = find.text('지우기');
    await tester.ensureVisible(delete);
    await tester.pumpAndSettle();
    await tester.tap(delete);
    await settle(tester);
    expect(c.data.notes, isEmpty);
    expect(find.bySemanticsLabel(RegExp('^내 일정')), findsNothing);
  });

  testWidgets('하루 회고: 저녁에 열어 못 한 일을 다음 날로 넘기고 한 줄을 남겨요', (tester) async {
    now = DateTime(2026, 12, 2, 19);
    final (c, _) = await seed(tester);
    await tester.runAsync(() async {
      await c.setTaskDone(task(c, '기출 2회독').id, true);
    });
    await open(tester, c);

    await tapLabel(tester, '오늘 돌아보기 · 한 일, 못 한 일, 한 줄');
    expect(find.text('한 일 1'), findsOneWidget);
    expect(find.text('못 한 일 1'), findsOneWidget);
    await tester.tap(find.text('못 한 일 모두 다음 날 빈 시간으로'));
    await settle(tester);
    expect(find.text('1개를 다음 날로 옮겼어요. 알림도 바꿨어요.'), findsOneWidget);
    final moved = task(c, '판례 정리');
    expect((moved.onDay, moved.start), (thu, DateTime(2026, 12, 3, 17)));

    await tester.enterText(find.byType(TextField), '오후엔 졸려서 판례를 못 함');
    final save = find.text('저장');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await settle(tester);
    expect(c.data.reviewOn(wed)?.body, '오후엔 졸려서 판례를 못 함');
    expect(find.bySemanticsLabel('회고 · 오후엔 졸려서 판례를 못 함'), findsOneWidget);
  });

  testWidgets('주간 기록: 옮긴 할 일은 "수 → 목 | 남음", 다음 날 끝내면 "완료"', (tester) async {
    final (c, _) = await seed(tester);
    await open(tester, c);
    await tester.tap(find.text('미루기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('다음 날 빈 시간 · 내일 17:00'));
    await settle(tester);

    await tester.tap(find.byTooltip('캘린더'));
    await tester.pumpAndSettle();
    final left = find.bySemanticsLabel('판례 정리, 수요일에서 목요일로 옮김, 남음');
    await tester.ensureVisible(left);
    await tester.pumpAndSettle();
    expect(left, findsOneWidget);
    expect(find.text('수 → 목'), findsWidgets);

    now = DateTime(2026, 12, 3, 18);
    await tester.runAsync(() => c.setTaskDone(task(c, '판례 정리').id, true));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('판례 정리, 수요일에서 목요일로 옮김, 완료'), findsOneWidget);
  });
}
