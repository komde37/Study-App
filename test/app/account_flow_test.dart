import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/app/account_controller.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/account/account_service.dart';
import 'package:study_planner/data/calendar/calendar_source.dart';
import 'package:study_planner/data/ai/reason_client.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/data/sync/sync_engine.dart';
import 'package:study_planner/domain/quick_capture.dart';
import 'package:study_planner/features/home/now_reason.dart';

import '../support/fake_account.dart';
import '../support/fake_health_source.dart';
import '../support/fake_sync_remote.dart';

/// 계정(이메일 코드) · 자동 동기화 · "AI로 쓰기". 폰 A에 기록이 있고, 새 폰 B에서 로그인해요.
void main() {
  final wed = DateTime(2026, 12, 2);
  var now = DateTime(2026, 12, 2, 14, 10);
  late FakeSyncRemote server;
  late AppDatabase dbA;
  late AppDatabase dbB;
  late FakeAccountService accounts;
  late FakeReasonClient ai;
  late AccountController account;
  late HomeController c;

  setUp(() async {
    now = DateTime(2026, 12, 2, 14, 10);
    server = FakeSyncRemote();
    dbA = memoryDb();
    dbB = memoryDb();
    // 폰 A: 시험, 과목, 할 일을 만들고 서버에 올려 둬요.
    final a = StudyRepository(dbA);
    await a.setExam('9급', DateTime(2027, 3, 20));
    final law = await a.addSubject(name: '행정법', dailyGoalMinutes: 120);
    await a.addTask(subjectId: law.id, title: '판례 정리', day: wed, start: DateTime(2026, 12, 2, 16));
    await SyncEngine(dbA, server, clock: () => now).sync(userId: FakeAccountService.userId);

    accounts = FakeAccountService();
    ai = FakeReasonClient();
    final study = StudyRepository(dbB);
    account = AccountController(
      service: accounts,
      study: study,
      sync: (user) => SyncEngine(dbB, server, clock: () => now).sync(userId: user),
      reasons: ai,
      clock: () => now,
    );
    c = HomeController(
      health: syncWith(FakeHealthSource(state: HealthAccess.granted), dbB),
      study: study,
      calendar: FakeCalendarSource(state: CalendarAccess.notAsked),
      reminders: FakeReminders(),
      account: account,
      clock: () => now,
    );
    await account.start();
    await c.refresh();
  });

  tearDown(() async {
    account.dispose();
    await dbA.close();
    await dbB.close();
  });

  int serverTasks() => server.tables['tasks']?.length ?? 0;

  test('새 폰에서 이메일 코드로 로그인하면 다른 폰의 기록을 받아 와요', () async {
    expect(c.needsSetup, isTrue);
    await account.sendCode(' me@example.com ');
    expect(accounts.sentTo, ['me@example.com']);
    await account.verifyCode('me@example.com', '123456');

    expect(account.signedIn, isTrue);
    expect(account.lastSync, now);
    expect(c.needsSetup, isFalse);
    expect(c.data.exam?.name, '9급');
    expect(c.data.tasks.map((t) => t.title), ['판례 정리']);
  });

  test('틀린 코드는 로그인되지 않아요', () async {
    await expectLater(
      account.verifyCode('me@example.com', '000000'),
      throwsA(isA<AccountException>().having((e) => e.problem, 'problem', AccountProblem.badCode)),
    );
    expect(account.signedIn, isFalse);
    expect(c.needsSetup, isTrue);
  });

  test('로그인한 뒤에는 고칠 때마다 서버에 올리고, 로그아웃하면 멈춰요', () async {
    await account.verifyCode('me@example.com', '123456');
    final law = c.data.subjects.single.id;
    await c.saveCapture(parse('내일 단어 50개'), kind: CaptureKind.task, subjectId: law);
    await account.requestSync();
    expect(serverTasks(), 2);

    await account.signOut();
    await c.saveCapture(parse('모레 모의고사'), kind: CaptureKind.task, subjectId: law);
    await account.requestSync();
    expect(serverTasks(), 2);
    // 폰의 기록은 그대로예요.
    expect(c.data.tasks.length, 3);
  });

  test('인터넷이 끊기면 실패를 표시하고, 다음에 앱을 열 때 다시 맞춰요', () async {
    await account.verifyCode('me@example.com', '123456');
    server.offline = true;
    await c.saveCapture(parse('단어 50개'), kind: CaptureKind.task, subjectId: c.data.subjects.single.id);
    await account.requestSync();
    expect(account.syncFailed, isTrue);
    expect(serverTasks(), 1);

    server.offline = false;
    await c.refresh();
    await account.requestSync();
    expect(account.syncFailed, isFalse);
    expect(serverTasks(), 2);
  });

  test('계정 삭제: 서버 계정을 지우고 로그아웃해요. 폰의 기록은 그대로예요', () async {
    await account.verifyCode('me@example.com', '123456');
    await account.deleteAccount();
    expect((accounts.deleted, account.signedIn), (1, false));
    expect(c.data.tasks.map((t) => t.title), ['판례 정리']);
  });

  test('AI 동의는 이 폰에만 두고 서버로 올리지 않아요', () async {
    await account.verifyCode('me@example.com', '123456');
    expect(account.aiConsent, isFalse);
    await account.setAiConsent(true);
    await account.requestSync();
    expect(account.aiConsent, isTrue);
    expect(server.tables['settings']?.keys ?? const <String>[], isNot(contains(AccountController.consentKey)));
  });

  test('AI로 쓰기: 하루 3번, 받은 문장은 그 할 일이 바뀔 때까지 두고, 다 쓰면 문장 틀 그대로', () async {
    await account.verifyCode('me@example.com', '123456');
    await account.loadQuota();
    expect(account.quota, const ReasonQuota(limit: 3, remaining: 3));
    await account.loadQuota();
    expect(ai.quotaCalls, 1);

    final task = c.data.tasks.single;
    expect(account.aiReasonFor(task), isNull);
    final r = await account.writeReason(task, reasonInput(c.data, task));
    expect(r, isA<ReasonWritten>());
    expect(account.aiReasonFor(task), ai.text);
    expect(account.quota?.remaining, 2);

    // 제목이 바뀌면 받은 문장은 쓰지 않아요.
    expect(account.aiReasonFor(task.copyWith(title: '판례 정리 2회독')), isNull);

    await account.writeReason(task, reasonInput(c.data, task));
    await account.writeReason(task, reasonInput(c.data, task));
    final out = await account.writeReason(task, reasonInput(c.data, task));
    expect(out, isA<ReasonOutOfQuota>());
    expect(account.quota?.remaining, 0);
  });

  test('받은 문장은 앱을 다시 열어도 남아요', () async {
    await account.verifyCode('me@example.com', '123456');
    final task = c.data.tasks.single;
    await account.writeReason(task, reasonInput(c.data, task));

    final again = AccountController(
      service: accounts,
      study: StudyRepository(dbB),
      sync: (_) async => const SyncResult(pushed: 0, pulled: 0),
      reasons: ai,
      clock: () => now,
    );
    addTearDown(again.dispose);
    await again.start();
    expect(again.aiReasonFor(task), ai.text);
  });
}

/// 빠른 기록 한 줄(할 일로).
Capture parse(String line) => parseCapture(line, today: DateTime(2026, 12, 2));
