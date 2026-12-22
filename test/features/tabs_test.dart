import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/design/tokens.dart';
import 'package:study_planner/domain/health_days.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

/// 6단계: 아래 탭으로 캘린더, 타이머, 건강, 목표 화면을 오가요.
void main() {
  final today = DateTime(2026, 11, 28);
  var now = DateTime(2026, 11, 28, 14, 10);
  setUp(() => now = DateTime(2026, 11, 28, 14, 10));

  void setUpView(WidgetTester tester, [Size size = const Size(390, 844)]) {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// 시험, 과목 둘(행정법 2시간, 영어 1시간), 오늘 16시 할 일과 시간 없는 할 일, 18시 학원 수업.
  /// 어젯밤 푹 자서 컨디션이 좋아요.
  Future<(HomeController, FakeHealthSource)> seed(WidgetTester tester) async {
    final db = memoryDb();
    addTearDown(db.close);
    final source = FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 645, hrv: 78));
    final calendar = FakeCalendarSource(
      events: [
        CalendarEvent(id: 'ev1', title: '학원 수업', start: DateTime(2026, 11, 28, 18), end: DateTime(2026, 11, 28, 20)),
      ],
    );
    final c = controllerWith(source, clock: () => now, db: db, calendar: calendar);
    await tester.runAsync(() async {
      final repo = StudyRepository(db);
      await repo.setExam('9급', DateTime(2027, 3, 20));
      final law = await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
      await repo.addSubject(name: '영어', dailyGoalMinutes: 60);
      await repo.addTask(subjectId: law.id, title: '기출 2회독', day: today, start: DateTime(2026, 11, 28, 16));
      await repo.addTask(subjectId: law.id, title: '단어 Day 23', day: today);
      await c.refresh();
    });
    return (c, source);
  }

  Future<void> open(WidgetTester tester, HomeController c) async {
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  Future<void> goTo(WidgetTester tester, String tab) async {
    await tester.tap(find.byTooltip(tab));
    await tester.pumpAndSettle();
  }

  int visibleBadges(WidgetTester tester) =>
      tester.widgetList<Badge>(find.byType(Badge)).where((b) => b.isLabelVisible).length;

  testWidgets('아래 탭으로 다섯 화면을 오가고, 뒤로 가기를 누르면 홈으로 와요', (tester) async {
    for (final size in const [Size(390, 844), Size(360, 740), Size(412, 915)]) {
      setUpView(tester, size);
      final (c, _) = await seed(tester);
      await open(tester, c);
      expect(find.text('11월 28일 토요일'), findsOneWidget);

      await goTo(tester, '캘린더');
      expect(find.text('오늘 일정'), findsOneWidget);
      expect(find.text('학원 수업'), findsOneWidget);
      expect(find.text('기출 2회독'), findsOneWidget);
      expect(find.text('시간 없이'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^휴대폰 캘린더 연결됨, 이번 주 일정 1개')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '캘린더 $size');

      await goTo(tester, '타이머');
      expect(find.text('분류 골라 시작하기'), findsOneWidget);
      expect(find.text('오늘 기록'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '타이머 $size');

      await goTo(tester, '건강');
      expect(find.text('Health Connect'), findsOneWidget);
      expect(find.text('연결됨'), findsOneWidget);
      expect(find.text('내 평소 · 최근 28일'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '건강 $size');

      await goTo(tester, '설정');
      expect(find.text('D-112'), findsOneWidget);
      expect(find.text('3:00'), findsOneWidget);
      expect(find.text('분류'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^하루 집중 목표 3시간,')), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '설정 $size');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('11월 28일 토요일'), findsOneWidget, reason: '뒤로 가기는 홈으로');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('설정 탭: 컨디션 제안을 받아들이면 오늘 집중 목표만 30분 늘고, 탭의 빨간 점이 사라져요', (tester) async {
    setUpView(tester);
    final (c, _) = await seed(tester);
    await open(tester, c);
    expect(visibleBadges(tester), 1);

    await goTo(tester, '설정');
    expect(find.text('평소보다 좋아요. 오늘 집중 목표를 30분 늘릴까요?'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('오늘 집중 목표 30분 늘리기'));
    await settle(tester);
    expect(c.data.todayGoal, 210);
    expect(find.text('오늘은 3:30 (+30분)'), findsOneWidget);
    expect(find.text('오늘 집중 목표를 30분 늘렸어요.'), findsOneWidget);
    expect(visibleBadges(tester), 0);

    await tester.tap(find.bySemanticsLabel(RegExp('^컨디션 제안')));
    await settle(tester);
    expect(c.studyState.suggestGoals, isFalse);
    expect(find.text('꺼짐'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('포인트 색 보라'));
    await settle(tester);
    expect(c.data.accent, AccentColor.purple);

    await tester.tap(find.bySemanticsLabel(RegExp('^9급 D-112')));
    await tester.pumpAndSettle();
    expect(find.text('다가오는 날'), findsOneWidget);
    // 다가오는 날은 정하지 않아도 돼요: 지우면 홈 머리줄의 D-day도 사라져요.
    await tester.ensureVisible(find.text('다가오는 날 지우기'));
    await tester.tap(find.text('다가오는 날 지우기'));
    await settle(tester);
    expect(c.data.exam, isNull);
    expect(find.bySemanticsLabel('다가오는 날 정하기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('설정 탭: 분류 타일을 눌러 집중 목표를 고치면 합계와 비율이 바뀌어요', (tester) async {
    setUpView(tester);
    final (c, _) = await seed(tester);
    await open(tester, c);
    await goTo(tester, '설정');
    expect(find.bySemanticsLabel('행정법 하루 2시간, 전체의 67%, 고치기'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp('^영어 하루')));
    await tester.pumpAndSettle();
    expect(find.text('분류 고치기'), findsOneWidget);
    await tester.tap(find.byTooltip('목표 늘리기'));
    await tester.pump();
    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(find.bySemanticsLabel(RegExp('^하루 집중 목표 3시간 30분,')), findsOneWidget);
    expect(find.bySemanticsLabel('행정법 하루 2시간, 전체의 57%, 고치기'), findsOneWidget);
  });

  testWidgets('캘린더 탭: 오른쪽 동그라미를 누르면 완료, 다른 날을 골라 할 일을 더해요', (tester) async {
    setUpView(tester);
    final (c, _) = await seed(tester);
    await open(tester, c);
    await goTo(tester, '캘린더');

    await tester.tap(find.bySemanticsLabel('기출 2회독 완료'));
    await settle(tester);
    expect(c.data.tasks.firstWhere((t) => t.title == '기출 2회독').done, isTrue);
    // 날짜 줄과 하루 요약 줄이 같이 바뀌어요.
    expect(find.bySemanticsLabel(RegExp('^11월 28일 토요일, 오늘, 할 일 2개 중 1개 완료')), findsOneWidget);
    expect(find.textContaining('할 일 1/2'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp('^11월 29일 일요일')));
    await tester.pumpAndSettle();
    expect(find.text('내일 일정'), findsOneWidget);
    expect(find.text('학원 수업'), findsNothing);

    await tester.tap(find.bySemanticsLabel('할 일 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '모의고사');
    await tester.pump();
    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await settle(tester);
    final added = c.data.tasks.singleWhere((t) => t.title == '모의고사');
    expect(added.onDay, DateTime(2026, 11, 29));
    expect(find.text('모의고사'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('캘린더 탭: 다음 주로 넘겨 일정을 보고 할 일을 더해요', (tester) async {
    setUpView(tester);
    final (c, _) = await seed(tester);
    (c.calendar as FakeCalendarSource).events = [
      CalendarEvent(id: 'ev2', title: '모의고사', start: DateTime(2026, 12, 1, 9), end: DateTime(2026, 12, 1, 12)),
    ];
    await tester.runAsync(c.refresh);
    await open(tester, c);
    await goTo(tester, '캘린더');

    await tester.tap(find.bySemanticsLabel('다음 주 보기'));
    await tester.pumpAndSettle();
    expect(find.text('11월 30일 일정'), findsOneWidget, reason: '다음 주 월요일을 골라요');
    await tester.tap(find.bySemanticsLabel(RegExp('^12월 1일 화요일')));
    await tester.pumpAndSettle();
    expect(find.text('모의고사'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('할 일 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '오답 정리');
    await tester.pump();
    await tester.ensureVisible(find.text('저장'));
    await tester.tap(find.text('저장'));
    await settle(tester);
    expect(c.data.tasks.singleWhere((t) => t.title == '오답 정리').onDay, DateTime(2026, 12, 1));
    expect(find.text('오답 정리'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('이번 주 보기'));
    await tester.pumpAndSettle();
    expect(find.text('오늘 일정'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('캘린더 탭: 일정이 바뀌면 빨간 타일과 탭 점으로 알려요', (tester) async {
    setUpView(tester);
    final db = memoryDb();
    addTearDown(db.close);
    final lesson = CalendarEvent(
      id: 'ev1',
      title: '학원 수업',
      start: DateTime(2026, 11, 28, 14),
      end: DateTime(2026, 11, 28, 16),
    );
    final calendar = FakeCalendarSource(events: [lesson]);
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar);
    await tester.runAsync(() async {
      final repo = StudyRepository(db);
      final law = await repo.addSubject(name: '행정법');
      await repo.addTask(
        subjectId: law.id,
        title: '수업 복습',
        day: today,
        start: DateTime(2026, 11, 28, 16, 30),
        link: EventLink.to(lesson),
      );
      calendar.events = [
        CalendarEvent(id: 'ev1', title: '학원 수업', start: DateTime(2026, 11, 28, 15), end: DateTime(2026, 11, 28, 17)),
      ];
      await c.refresh();
    });
    await open(tester, c);
    // 앱을 열면 변경 화면이 먼저 떠요. 나중에로 닫아요.
    await tester.tap(find.byTooltip('나중에'));
    await tester.pumpAndSettle();
    expect(visibleBadges(tester), 1);

    await goTo(tester, '캘린더');
    expect(find.text('일정 변경 1'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('캘린더 일정 변경 1개 확인하기'));
    await tester.pumpAndSettle();
    expect(find.text('일정이 바뀌었어요'), findsOneWidget);
  });

  testWidgets('캘린더 탭: 알림이 꺼져 있으면 빨간 점과 안내 타일로 알리고, 누르면 설정을 열어요', (tester) async {
    for (final size in const [Size(390, 844), Size(360, 740)]) {
      setUpView(tester, size);
      final db = memoryDb();
      addTearDown(db.close);
      final calendar = FakeCalendarSource();
      final reminders = FakeReminders()..on = false;
      final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar, reminders: reminders);
      await tester.runAsync(() async {
        final repo = StudyRepository(db);
        final law = await repo.addSubject(name: '행정법');
        await repo.addTask(subjectId: law.id, title: '기출 2회독', day: today, start: DateTime(2026, 11, 28, 16));
        await repo.setSetting(HomeController.notifyAskedKey, '1');
        await c.refresh();
      });
      await open(tester, c);
      expect(visibleBadges(tester), 1);

      await goTo(tester, '캘린더');
      expect(find.text('알림이 꺼져 있어요. 눌러서 켜기'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '알림 안내 $size');
      await tester.tap(find.bySemanticsLabel(RegExp('^알림이 꺼져 있어요')));
      await settle(tester);
      expect(calendar.settingsOpened, 1);

      // 설정에서 켜고 돌아오면 안내와 점이 사라져요.
      reminders.on = true;
      await tester.runAsync(c.refresh);
      await tester.pumpAndSettle();
      expect(find.text('알림이 꺼져 있어요. 눌러서 켜기'), findsNothing);
      expect(visibleBadges(tester), 0);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('앱을 켜 둔 채 시간이 지나면 지금 할 일이 바뀌고, 자정을 넘기면 새 날로 넘어가요', (tester) async {
    setUpView(tester);
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db);
    await tester.runAsync(() async {
      final repo = StudyRepository(db);
      final law = await repo.addSubject(name: '행정법');
      await repo.addTask(subjectId: law.id, title: '판례 읽기', day: today, start: DateTime(2026, 11, 28, 14));
      await repo.addTask(subjectId: law.id, title: '기출 풀기', day: today, start: DateTime(2026, 11, 28, 16));
      await repo.addTask(
        subjectId: law.id,
        title: '일요일 모의고사',
        day: DateTime(2026, 11, 29),
        start: DateTime(2026, 11, 29, 9),
      );
      await c.refresh();
    });
    await open(tester, c);
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, .*판례 읽기')), findsOneWidget);

    // 14시 할 일을 30분 넘기면 다음 할 일로 넘어가요.
    now = DateTime(2026, 11, 28, 14, 45);
    await tester.pump(const Duration(minutes: 1));
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, .*기출 풀기')), findsOneWidget);

    // 자정을 넘기면 새 날짜로 다시 읽어요.
    now = DateTime(2026, 11, 29, 0, 5);
    await tester.pump(const Duration(minutes: 1));
    await settle(tester);
    expect(find.text('11월 29일 일요일'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, .*일요일 모의고사')), findsOneWidget);
    // 고른 날도 새 오늘로 넘어가서 "오늘 일정"에 일요일 할 일이 보여요.
    expect(find.text('오늘 일정'), findsOneWidget);
    expect(find.text('일요일 모의고사'), findsWidgets);
    await goTo(tester, '캘린더');
    expect(find.text('오늘 일정'), findsOneWidget);
  });

  testWidgets('홈의 오늘 일정은 끝난 일정을 빼고 남은 것만, 캘린더 탭은 하루 전체를 보여요', (tester) async {
    setUpView(tester);
    final db = memoryDb();
    addTearDown(db.close);
    final calendar = FakeCalendarSource(
      events: [
        CalendarEvent(id: 'am', title: '아침 스터디', start: DateTime(2026, 11, 28, 9), end: DateTime(2026, 11, 28, 11)),
        CalendarEvent(id: 'pm', title: '학원 수업', start: DateTime(2026, 11, 28, 18), end: DateTime(2026, 11, 28, 20)),
      ],
    );
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar);
    await tester.runAsync(() async {
      await StudyRepository(db).addSubject(name: '행정법');
      await c.refresh();
    });
    await open(tester, c);
    expect(find.bySemanticsLabel('캘린더 일정 학원 수업, 18:00부터 20:00까지'), findsOneWidget);
    expect(find.text('아침 스터디'), findsNothing);

    // 캘린더 탭은 그날 시간표라 끝난 일정도 보여요.
    await goTo(tester, '캘린더');
    expect(find.text('아침 스터디'), findsOneWidget);
    expect(find.text('학원 수업'), findsOneWidget);
  });

  testWidgets('며칠에 걸친 일정과 자정을 넘기는 일정은 그날 몫만 시간으로 보여요', (tester) async {
    setUpView(tester);
    final db = memoryDb();
    addTearDown(db.close);
    final calendar = FakeCalendarSource(
      events: [
        // 금요일 9시부터 일요일 18시까지. 오늘(토요일)은 하루 종일이에요.
        CalendarEvent(id: 'camp', title: '기숙 캠프', start: DateTime(2026, 11, 27, 9), end: DateTime(2026, 11, 29, 18)),
        CalendarEvent(id: 'night', title: '야간 자습', start: DateTime(2026, 11, 28, 23), end: DateTime(2026, 11, 29, 1)),
      ],
    );
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db, calendar: calendar);
    await tester.runAsync(() async {
      await StudyRepository(db).addSubject(name: '행정법');
      await c.refresh();
    });
    await open(tester, c);
    expect(find.bySemanticsLabel('캘린더 일정 기숙 캠프, 종일'), findsOneWidget);
    expect(find.bySemanticsLabel('캘린더 일정 야간 자습, 23시부터'), findsOneWidget);

    await goTo(tester, '캘린더');
    expect(find.text('종일'), findsOneWidget);
    expect(find.text('23시~'), findsOneWidget);
    expect(find.bySemanticsLabel('캘린더 일정 야간 자습, 23시부터'), findsOneWidget);
    await tester.tap(find.text('29'));
    await tester.pumpAndSettle();
    expect(find.text('~18시'), findsOneWidget);
    expect(find.bySemanticsLabel('캘린더 일정 기숙 캠프, 18시까지'), findsOneWidget);
    expect(find.text('~1시'), findsOneWidget);

    // 할 일은 그날 시작하는 일정에만 붙여요(전날부터 이어지는 일정은 빼요).
    expect([for (final e in c.data.linkableEventsOn(DateTime(2026, 11, 28))) e.id], ['night']);
    expect(c.data.linkableEventsOn(DateTime(2026, 11, 29)), isEmpty);
  });

  testWidgets('건강 탭: 연결 끊기는 한 번 더 눌러야 하고, 끊으면 연결하기로 바뀌어요', (tester) async {
    setUpView(tester);
    final (c, source) = await seed(tester);
    await open(tester, c);
    await goTo(tester, '건강');

    await tester.ensureVisible(find.text('건강앱 연결 끊기'));
    await tester.tap(find.text('건강앱 연결 끊기'));
    await tester.pump();
    expect(source.disconnectCount, 0);
    expect(find.text('한 번 더 누르면 끊어요'), findsOneWidget);

    await tester.tap(find.text('한 번 더 누르면 끊어요'));
    await settle(tester);
    expect(source.disconnectCount, 1);
    expect(find.text('연결을 끊고 저장해 둔 건강 요약도 지웠어요.'), findsOneWidget);
    expect(find.text('연결하기'), findsOneWidget);
    expect(find.text('건강앱 연결 끊기'), findsNothing);
    expect(find.text('내 평소 · 기록 모으는 중'), findsOneWidget);
  });

  testWidgets('건강 탭: 연결 확인에서 허용한 항목과 넘어온 기록을 보여 주고, 빠진 항목을 허용하면 다시 확인해요', (tester) async {
    // 좁은 폰(344)과 큰 글씨(1.3배)는 crawl_test가 이 창까지 열어서 봐요(숫자 글꼴을 실제로 읽어야 해서요).
    setUpView(tester);
    final (c, source) = await seed(tester);
    const samsung = 'com.sec.android.app.shealth';
    source.samples = [
      for (final s in source.samples)
        HealthSample(s.kind, s.start, s.end, s.value, s.kind == SampleKind.hrv ? 'com.example.watch' : samsung),
    ];
    source.granted = {HealthItem.sleep, HealthItem.steps, HealthItem.workout};
    await tester.runAsync(c.refresh);
    await open(tester, c);
    await goTo(tester, '건강');

    expect(find.text('삼성 헬스를 쓰면'), findsNothing);
    await tester.ensureVisible(find.text('연결 확인'));
    await tester.tap(find.text('연결 확인'));
    await tester.pump();
    expect(find.text('Health Connect에서 지난 29일을 읽는 중이에요'), findsOneWidget);
    await settle(tester);

    expect(find.text('14:10에 지난 29일을 다시 읽었어요.'), findsOneWidget);
    expect(find.text('29일 중 29일 기록 · 삼성 헬스'), findsNWidgets(2), reason: '수면, 걸음');
    expect(find.text('29일 중 28일 기록 · 삼성 헬스'), findsOneWidget, reason: '오늘 운동은 저녁이라 아직');
    expect(find.bySemanticsLabel('회복(HRV), 허용 안 됨'), findsOneWidget);
    expect(tester.takeException(), isNull);

    source.grantedAfterRequest = HealthItem.values.toSet();
    await tester.ensureVisible(find.text('빠진 항목 허용하기'));
    await tester.tap(find.text('빠진 항목 허용하기'));
    await settle(tester);
    expect(source.requestCount, 1);
    expect(find.text('빠진 항목 허용하기'), findsNothing);
    expect(find.bySemanticsLabel('회복(HRV), 29일 중 29일 기록 · com.example.watch'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 다시 읽은 기록이 홈에도 바로 들어가요.
    expect(c.data.todayHealth.hrv, 78);
  });

  testWidgets('건강 탭: Health Connect에 기록이 하나도 없으면 삼성 헬스 동기화를 확인하라고 알려 줘요', (tester) async {
    setUpView(tester);
    final (c, source) = await seed(tester);
    source.samples = [];
    await open(tester, c);
    await goTo(tester, '건강');
    await tester.ensureVisible(find.text('연결 확인'));
    await tester.tap(find.text('연결 확인'));
    await settle(tester);

    expect(find.text('기록 없음'), findsNWidgets(4));
    expect(find.textContaining('삼성 헬스 › 설정 › Health Connect에서 동기화가 켜져 있는지'), findsOneWidget);
    expect(find.text('빠진 항목 허용하기'), findsNothing);
  });

  testWidgets('건강 탭: 연결 확인에서 읽지 못하면 오류와 다시 확인하기를 보여 줘요', (tester) async {
    setUpView(tester);
    final (c, source) = await seed(tester);
    await open(tester, c);
    await goTo(tester, '건강');
    source.readError = StateError('rate limit');
    await tester.ensureVisible(find.text('연결 확인'));
    await tester.tap(find.text('연결 확인'));
    await settle(tester);
    expect(find.text('건강앱에서 읽지 못했어요. 잠시 뒤 다시 해 주세요.'), findsOneWidget);
    expect(find.textContaining('rate limit'), findsOneWidget);

    source.readError = null;
    await tester.tap(find.text('다시 확인하기'));
    await settle(tester);
    expect(find.text('29일 중 29일 기록'), findsNWidgets(3));
  });

  testWidgets('타이머 탭: 오늘 기록을 눌러 잘못 잰 기록을 지워요(두 번 눌러야 지워요)', (tester) async {
    setUpView(tester);
    final (c, _) = await seed(tester);
    await tester.runAsync(() async {
      final law = c.studyState.subjects.firstWhere((s) => s.name == '행정법');
      final eng = c.studyState.subjects.firstWhere((s) => s.name == '영어');
      await c.study.startTimer(subjectId: law.id, now: DateTime(2026, 11, 28, 9));
      await c.study.stopTimer(DateTime(2026, 11, 28, 10, 30));
      await c.study.startTimer(subjectId: eng.id, now: DateTime(2026, 11, 28, 11));
      await c.study.stopTimer(DateTime(2026, 11, 28, 11, 40));
      await c.refresh();
    });
    await open(tester, c);
    await goTo(tester, '타이머');
    await tester.ensureVisible(find.bySemanticsLabel(RegExp('^오늘 기록 2개, 보고 고치기')));
    await tester.tap(find.bySemanticsLabel(RegExp('^오늘 기록 2개, 보고 고치기')));
    await tester.pumpAndSettle();
    expect(find.text('합계 2시간 10분 · 잘못 잰 기록은 지울 수 있어요.'), findsOneWidget);
    expect(find.text('11:00–11:40 · 40분'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('영어 11:00 기록 지우기'));
    await tester.pumpAndSettle();
    expect(c.studyState.sessions, hasLength(2), reason: '한 번 누르면 묻기만 해요');
    await tester.tap(find.text('한 번 더 누르면 지워요'));
    await settle(tester);
    expect(c.studyState.sessions, hasLength(1));
    expect(find.text('11:00–11:40 · 40분'), findsNothing);
    expect(find.text('합계 1시간 30분 · 잘못 잰 기록은 지울 수 있어요.'), findsOneWidget);
    expect(c.data.studiedMinutes[c.studyState.subjects.firstWhere((s) => s.name == '영어').id], isNull);
  });

  testWidgets('타이머 탭: 자정을 넘겨 잰 기록도 오늘 기록에 보이고, 합계는 오늘 몫만 세요', (tester) async {
    setUpView(tester);
    final (c, _) = await seed(tester);
    await tester.runAsync(() async {
      final law = c.studyState.subjects.firstWhere((s) => s.name == '행정법');
      await c.study.startTimer(subjectId: law.id, now: DateTime(2026, 11, 27, 20));
      await c.study.stopTimer(DateTime(2026, 11, 27, 21));
      await c.study.startTimer(subjectId: law.id, now: DateTime(2026, 11, 27, 23, 10));
      await c.study.stopTimer(DateTime(2026, 11, 28, 0, 40));
      await c.refresh();
    });
    await open(tester, c);
    await goTo(tester, '타이머');
    await tester.ensureVisible(find.bySemanticsLabel(RegExp('^오늘 기록 1개, 보고 고치기')));
    await tester.tap(find.bySemanticsLabel(RegExp('^오늘 기록 1개, 보고 고치기')));
    await tester.pumpAndSettle();
    expect(find.text('어제 23:10–00:40 · 1시간 30분'), findsOneWidget);
    expect(find.text('합계 40분 · 잘못 잰 기록은 지울 수 있어요.'), findsOneWidget);
    expect(find.byTooltip('행정법 어제 23:10 기록 지우기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('타이머 탭: 과목을 눌러 재고, 멈추면 오늘 기록에 남아요', (tester) async {
    setUpView(tester);
    final (c, _) = await seed(tester);
    await open(tester, c);
    await goTo(tester, '타이머');

    await tester.tap(find.bySemanticsLabel(RegExp('^영어 오늘')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('집중 중'), findsOneWidget);
    expect(c.studyState.running?.subjectId, isNotNull);

    now = now.add(const Duration(minutes: 20));
    await tester.pump(const Duration(seconds: 1));
    // 시계는 자리마다 따로 굴러가서, 화면 읽기 문구로 확인해요.
    expect(find.bySemanticsLabel(RegExp('^영어 타이머 20:00')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.bySemanticsLabel('멈추기'));
    await settle(tester);
    expect(find.text('집중 중'), findsNothing);
    expect(c.studyState.running, isNull);
    expect(find.text('0:20'), findsOneWidget, reason: '오늘 기록에 영어 20분');
    expect(tester.takeException(), isNull);
  });
}
