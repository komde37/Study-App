import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/account_controller.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/account/account_service.dart';
import 'package:study_planner/data/calendar/calendar_source.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/data/sync/sync_engine.dart';

import '../support/fake_account.dart';
import '../support/fake_health_source.dart';
import '../support/fake_sync_remote.dart';

/// 화면에서 본 계정 · AI: 홈의 이유 한 줄과 "AI로 쓰기", 로그인 창, 목표 탭의 "계정과 AI".
void main() {
  final wed = DateTime(2026, 12, 2);
  late DateTime now;

  setUp(() => now = DateTime(2026, 12, 2, 14, 10));

  void setUpView(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// 16시 "판례 정리"(행정법) 하나. [server]가 있으면 서버가 있는 빌드(계정 · AI)예요.
  Future<(HomeController, AccountController?, FakeReasonClient)> seed(
    WidgetTester tester, {
    bool server = true,
    bool signedIn = false,
    int limit = 3,
    int used = 0,
  }) async {
    final AppDatabase db = memoryDb();
    addTearDown(db.close);
    final study = StudyRepository(db);
    final ai = FakeReasonClient(limit: limit)..used = used;
    AccountController? account;
    if (server) {
      final remote = FakeSyncRemote();
      account = AccountController(
        service: FakeAccountService(
          signedIn: signedIn ? const Account(id: FakeAccountService.userId, email: 'me@example.com') : null,
        ),
        study: study,
        sync: (user) => SyncEngine(db, remote, clock: () => now).sync(userId: user),
        reasons: ai,
        clock: () => now,
      );
      addTearDown(account.dispose);
    }
    final c = HomeController(
      health: syncWith(FakeHealthSource(state: HealthAccess.granted), db),
      study: study,
      calendar: FakeCalendarSource(state: CalendarAccess.notAsked),
      reminders: FakeReminders(),
      account: account,
      clock: () => now,
    );
    await tester.runAsync(() async {
      await study.setExam('9급', DateTime(2027, 3, 20));
      final law = await study.addSubject(name: '행정법', dailyGoalMinutes: 120);
      await study.addTask(subjectId: law.id, title: '판례 정리', day: wed, start: DateTime(2026, 12, 2, 16));
      await account?.start();
      await c.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    return (c, account, ai);
  }

  Future<void> open(WidgetTester tester, HomeController c) async {
    setUpView(tester);
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
  }

  /// 저장 · 서버 응답(가짜)이 끝나게 진짜 시간을 조금 보내요.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final f = find.text(text).last;
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await settle(tester);
  }

  Future<void> goGoal(WidgetTester tester) async {
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
  }

  testWidgets('서버가 없는 빌드: 이유 한 줄은 문장 틀로 보이고, AI 버튼과 "계정과 AI"는 없어요', (tester) async {
    final (c, _, _) = await seed(tester, server: false);
    await open(tester, c);

    expect(find.text('16:00에 시작하는 가장 가까운 할 일이에요'), findsOneWidget);
    expect(find.bySemanticsLabel('이유: 16:00에 시작하는 가장 가까운 할 일이에요'), findsOneWidget);
    expect(find.textContaining('AI로 쓰기'), findsNothing);

    await goGoal(tester);
    expect(find.text('계정과 AI'), findsNothing);
  });

  testWidgets('"AI로 쓰기": 로그인 → 동의 → 한 문장. 받은 문장이 이유 줄을 바꾸고 버튼은 숨어요', (tester) async {
    final (c, account, ai) = await seed(tester);
    await open(tester, c);
    expect(find.text('AI로 쓰기'), findsOneWidget); // 로그인 전이라 남은 횟수는 몰라요.

    await tapText(tester, 'AI로 쓰기');
    expect(find.text('AI 이유 문구는 로그인하면 하루 3번 쓸 수 있어요'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'me@example.com');
    await tester.pump();
    await tapText(tester, '코드 받기');
    expect(find.text('me@example.com로 보낸 6자리 코드를 넣어요'), findsOneWidget);

    // 틀린 코드는 창에 빨간 글로 알려 줘요.
    await tester.enterText(find.byType(TextField), '000000');
    await tester.pump();
    await tapText(tester, '로그인');
    expect(find.text('코드가 맞지 않거나 시간이 지났어요. 새 코드를 받아 주세요'), findsOneWidget);

    // 메일에서 복사하면 앞뒤 빈칸이나 사이 띄어쓰기("123 456")가 따라와요. 숫자만 남겨서 받아요.
    const code = FakeAccountService.code;
    await tester.enterText(find.byType(TextField), '');
    await tester.enterText(find.byType(TextField), ' ${code.substring(0, 3)} ${code.substring(3)} ');
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, code);
    await tapText(tester, '로그인');
    expect(account!.signedIn, isTrue);

    // 로그인 창이 닫히고 바로 동의 창: 보내는 것과 보내지 않는 것.
    expect(find.text('보내는 것'), findsOneWidget);
    expect(find.text('· 건강 기록과 컨디션 점수'), findsOneWidget);
    await tapText(tester, '동의하고 쓰기');

    expect(ai.used, 1);
    expect((ai.inputs.single['task']! as Map)['title'], '판례 정리');
    expect(find.text(ai.text), findsOneWidget);
    expect(find.bySemanticsLabel('이유, AI가 쓴 문장: ${ai.text}'), findsOneWidget);
    expect(find.textContaining('AI로 쓰기'), findsNothing);

    // 할 일 시각을 바꾸면 문장 틀로 돌아가고, 오늘 남은 횟수가 보여요.
    await tester.runAsync(() async {
      await c.postponeTask(c.data.tasks.single.id, by: const Duration(hours: 1));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await settle(tester);
    expect(find.text('17:00에 시작하는 가장 가까운 할 일이에요'), findsOneWidget);
    expect(find.text('AI로 쓰기 · 2'), findsOneWidget);
    expect(find.bySemanticsLabel('AI로 이유 쓰기, 오늘 2번 남음'), findsOneWidget);
  });

  testWidgets('오늘 횟수를 다 쓰면 알려 주고, 이유 줄은 문장 틀 그대로예요', (tester) async {
    final (c, account, _) = await seed(tester, signedIn: true, limit: 1, used: 1);
    await tester.runAsync(() => account!.setAiConsent(true));
    await open(tester, c);
    expect(find.text('AI로 쓰기 · 0'), findsOneWidget);

    await tapText(tester, 'AI로 쓰기 · 0');
    expect(find.text('오늘 AI 문구 1번을 다 썼어요. 내일 다시 쓸 수 있어요'), findsOneWidget);
    expect(find.text('16:00에 시작하는 가장 가까운 할 일이에요'), findsOneWidget);
  });

  testWidgets('목표 탭 "계정과 AI": 계정 창을 열고, AI 동의를 켜고 끌 수 있어요', (tester) async {
    final (c, account, _) = await seed(tester, signedIn: true);
    await open(tester, c);
    await goGoal(tester);

    expect(find.text('계정과 AI'), findsOneWidget);
    expect(find.textContaining('me@example.com · '), findsOneWidget);
    expect(find.text('AI 이유 문구 · 꺼짐'), findsOneWidget);

    // 켤 때는 동의 창을 먼저 보여 줘요. "쓰지 않을래요"면 그대로 꺼져 있어요.
    await tapText(tester, 'AI 이유 문구 · 꺼짐');
    await tapText(tester, '쓰지 않을래요');
    expect(account!.aiConsent, isFalse);
    await tapText(tester, 'AI 이유 문구 · 꺼짐');
    await tapText(tester, '동의하고 쓰기');
    expect(account.aiConsent, isTrue);
    expect(find.text('AI 이유 문구 · 켜짐'), findsOneWidget);
    await tapText(tester, 'AI 이유 문구 · 켜짐');
    expect(account.aiConsent, isFalse);

    // 계정 창: 로그아웃하면 줄이 "로그인"으로 바뀌어요.
    await tester.tap(find.textContaining('me@example.com · '));
    await settle(tester);
    expect(find.text('지금 맞추기'), findsOneWidget);
    await tapText(tester, '로그아웃');
    expect(account.signedIn, isFalse);
    await tester.tapAt(const Offset(20, 20)); // 창 밖을 눌러 닫아요.
    await tester.pumpAndSettle();
    expect(find.text('로그인 · 다른 폰과 기록 맞추기'), findsOneWidget);
  });
}
