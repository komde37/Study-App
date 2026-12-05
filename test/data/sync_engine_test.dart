import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/data/sync/sync_engine.dart';
import 'package:study_planner/data/sync/sync_keys.dart';
import 'package:study_planner/design/tokens.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_sync_remote.dart';

/// 같은 계정으로 로그인한 폰 두 대(A, B)가 가짜 서버 하나로 기록을 맞추는지 봐요.
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late FakeSyncRemote server;
  late _Phone a;
  late _Phone b;
  final day = DateTime(2026, 12, 7);
  final readAt = DateTime(2026, 12, 7, 20);

  setUp(() {
    server = FakeSyncRemote();
    a = _Phone(server, DateTime(2026, 12, 7, 9));
    b = _Phone(server, DateTime(2026, 12, 7, 9));
  });
  tearDown(() async {
    await a.db.close();
    await b.db.close();
  });

  test('A에서 만든 과목·할 일·타이머 기록·시험 날짜가 B로 와요', () async {
    final law = await a.repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
    await a.repo.addTask(subjectId: law.id, title: '기출 2회독', day: day, start: DateTime(2026, 12, 7, 14));
    await a.repo.startTimer(subjectId: law.id, now: DateTime(2026, 12, 7, 9));
    await a.repo.stopTimer(DateTime(2026, 12, 7, 10));
    await a.repo.setExam('9급 공무원', DateTime(2027, 4, 4));

    final pushed = await a.sync();
    expect(pushed.pushed, 5);

    final got = await b.sync();
    expect(got.pulled, 5);
    final s = await b.repo.load(readAt);
    expect(s.subjects.single.name, '행정법');
    expect(s.subjects.single.dailyGoalMinutes, 120);
    expect(s.tasks.single.title, '기출 2회독');
    expect(s.tasks.single.start, DateTime(2026, 12, 7, 14));
    expect(s.sessions.single.end, DateTime(2026, 12, 7, 10));
    expect(s.exam!.name, '9급 공무원');

    // 다시 맞춰도 같은 줄을 두 번 넣지 않아요(1분 겹쳐 받아도).
    final again = await b.sync();
    expect(again.pulled, 0);
    expect((await b.repo.load(readAt)).sessions, hasLength(1));
    // 받은 줄은 다시 올리지 않아요.
    expect(again.pushed, 0);
  });

  test('두 폰이 같은 할 일을 따로 고치면 늦게 고친 쪽이 이겨요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    final id = await a.repo.addTask(subjectId: law.id, title: '기출', day: day);
    await a.sync();
    await b.sync();

    a.now = DateTime(2026, 12, 7, 10);
    b.now = DateTime(2026, 12, 7, 10, 5);
    final onA = (await a.repo.load(readAt)).tasks.single;
    final onB = (await b.repo.load(readAt)).tasks.single;
    await a.repo.updateTask(onA.copyWith(title: 'A에서 고침'));
    await b.repo.updateTask(onB.copyWith(title: 'B에서 고침'));

    // B가 먼저 올리고 A가 나중에 올려도, 더 늦게 고친 B가 이겨요.
    await b.sync();
    await a.sync();
    await b.sync();
    expect((await a.repo.load(readAt)).tasks.single.title, 'B에서 고침');
    expect((await b.repo.load(readAt)).tasks.single.title, 'B에서 고침');
    expect(server.row('tasks', id)!['title'], 'B에서 고침');
  });

  test('시계가 늦은 폰도, 받은 뒤에 고친 것은 이겨요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    await a.repo.addTask(subjectId: law.id, title: '기출', day: day);
    a.now = DateTime(2026, 12, 7, 18);
    await a.repo.setTaskDone((await a.repo.load(readAt)).tasks.single.id, true);
    await a.sync();

    // B의 시계는 A보다 8시간 늦어요.
    b.now = DateTime(2026, 12, 7, 10);
    await b.sync();
    await b.repo.setTaskDone((await b.repo.load(readAt)).tasks.single.id, false);
    await b.sync();
    await a.sync();
    expect((await a.repo.load(readAt)).tasks.single.done, isFalse);
  });

  test('지운 할 일은 다른 폰에서도 지워지고, 서버에는 제목이 남지 않아요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    final id = await a.repo.addTask(subjectId: law.id, title: '비밀 메모', day: day);
    await a.sync();
    await b.sync();
    expect((await b.repo.load(readAt)).tasks, hasLength(1));

    a.now = DateTime(2026, 12, 7, 11);
    await a.repo.deleteTask(id);
    await a.sync();
    expect(server.row('tasks', id)!['deleted'], isTrue);
    expect(server.row('tasks', id)!['title'], isNull);
    expect(await a.db.select(a.db.tombstones).get(), isEmpty, reason: '올린 지움 표시는 정리해요');

    await b.sync();
    expect((await b.repo.load(readAt)).tasks, isEmpty);
  });

  test('B가 지운 뒤에 A의 예전 고침이 와도 다시 살아나지 않아요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    final id = await a.repo.addTask(subjectId: law.id, title: '기출', day: day);
    await a.sync();
    await b.sync();

    a.now = DateTime(2026, 12, 7, 10);
    await a.repo.setTaskDone(id, true);
    b.now = DateTime(2026, 12, 7, 11);
    await b.repo.deleteTask(id);

    await a.sync(); // 10시 고침이 서버에 먼저 가요.
    await b.sync(); // 11시 지움이 이겨요.
    await a.sync();
    expect((await a.repo.load(readAt)).tasks, isEmpty);
    expect((await b.repo.load(readAt)).tasks, isEmpty);
  });

  test('재고 있는 타이머는 멈춘 뒤에 올라가요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    await a.repo.startTimer(subjectId: law.id, now: DateTime(2026, 12, 7, 9));
    await a.sync();
    await b.sync();
    expect((await b.repo.load(readAt)).sessions, isEmpty);

    await a.repo.stopTimer(DateTime(2026, 12, 7, 9, 50));
    await a.sync();
    await b.sync();
    expect((await b.repo.load(readAt)).sessions.single.end, DateTime(2026, 12, 7, 9, 50));
  });

  test('캘린더 일정 연결은 폰마다 따로라 올리지 않고, 받은 고침에도 그대로 남아요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    final event = CalendarEvent(
      id: 'ev1',
      title: '학원',
      start: DateTime(2026, 12, 7, 18),
      end: DateTime(2026, 12, 7, 20),
    );
    final id = await a.repo.addTask(subjectId: law.id, title: '예습', day: day, link: EventLink.to(event));
    await a.sync();
    expect(server.row('tasks', id)!.containsKey('linked_event_id'), isFalse);
    await b.sync();
    expect((await b.repo.load(readAt)).tasks.single.link, isNull);

    b.now = DateTime(2026, 12, 7, 12);
    final onB = (await b.repo.load(readAt)).tasks.single;
    await b.repo.updateTask(onB.copyWith(title: '예습(B)'));
    await b.sync();
    await a.sync();
    final onA = (await a.repo.load(readAt)).tasks.single;
    expect(onA.title, '예습(B)');
    expect(onA.link!.eventId, 'ev1');
  });

  test('과목보다 할 일이 먼저 오면, 받은 시각을 옮기지 않고 다음에 다시 받아요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    final id = await a.repo.addTask(subjectId: law.id, title: '기출', day: day);
    await a.sync();
    // 서버에서 과목 줄이 늦게 보이는 경우를 흉내 내요: 과목을 잠깐 빼 둬요.
    final subjectRow = server.tables['subjects']!.remove(law.id)!;

    await b.sync();
    expect((await b.repo.load(readAt)).tasks, isEmpty);
    expect(await b.repo.setting(SyncKeys.cursor('tasks')), isNull);

    server.putLate('subjects', subjectRow, syncedUs: server.nowUs += 1000);
    await b.sync();
    expect((await b.repo.load(readAt)).tasks.single.id, id);
  });

  test('서버에 늦게 끝난 저장도 1분 겹쳐 받아서 놓치지 않아요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    await a.sync();
    await b.sync();
    final cursor = int.parse((await b.repo.setting(SyncKeys.cursor('subjects')))!);

    // B가 받은 시각보다 30초 앞선 서버 시각으로 늦게 보인 줄.
    server.putLate('subjects', {
      'id': 'late',
      'name': '영어',
      'palette_index': 1,
      'daily_goal_minutes': 30,
      'sort_order': 1,
      'archived': false,
      'deleted': false,
      'updated_at': DateTime(2026, 12, 7, 9).millisecondsSinceEpoch,
    }, syncedUs: cursor - 30 * 1000 * 1000);
    await b.sync();
    expect({for (final s in (await b.repo.load(readAt)).subjects) s.name}, {law.name, '영어'});
  });

  test('인터넷이 끊겨 실패하면 올릴 것 표시가 남아 다음에 올라가요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    server.offline = true;
    await expectLater(a.sync(), throwsA(isA<SocketException>()));
    expect((await a.db.select(a.db.subjects).getSingle()).dirty, isTrue);

    server.offline = false;
    await a.sync();
    expect((await a.db.select(a.db.subjects).getSingle()).dirty, isFalse);
    expect(server.row('subjects', law.id)!['name'], '행정법');
  });

  test('폰에만 두는 설정(알림·건강 동의)은 올리지 않아요', () async {
    await a.repo.setSetting('notify.asked', 'yes');
    await a.repo.setHealthConsent(DateTime(2026, 12, 7));
    await a.repo.setAccent(AccentColor.purple);
    await a.sync();
    expect(server.tables['settings']!.keys, ['accent']);
  });

  test('1차에서 쓰던 기록은 처음 로그인할 때 모두 올리고, 다른 계정으로 바꾸면 다시 올려요', () async {
    // 1차 앱이 만든 줄처럼 고친 시각이 0이고 올릴 것 표시가 없는 줄.
    final law = await a.repo.addSubject(name: '행정법');
    await a.db.customStatement('UPDATE subjects SET updated_at = 0, dirty = 0');

    await a.sync();
    final first = server.row('subjects', law.id)!;
    expect(first['updated_at'], greaterThan(0), reason: '0이면 두 폰 중 누가 이길지 정할 수 없어요');

    final other = FakeSyncRemote();
    await SyncEngine(a.db, other, clock: () => a.now).sync(userId: 'user-2');
    expect(other.row('subjects', law.id)!['name'], '행정법');
  });

  test('연기한 할 일의 처음 날과 빠른 기록(일정 · 생각 · 회고)이 B로 오고, 지우면 B에서도 지워져요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    final id = await a.repo.addTask(subjectId: law.id, title: '판례', day: day, start: DateTime(2026, 12, 7, 16));
    final task = (await a.repo.load(readAt)).tasks.single;
    await a.repo.updateTask(task.moveTo(day: DateTime(2026, 12, 8), start: DateTime(2026, 12, 8, 16)));
    final eventId = await a.repo.addNote(
      kind: NoteKind.event,
      day: day,
      body: '스터디',
      start: DateTime(2026, 12, 7, 19),
      end: DateTime(2026, 12, 7, 21),
    );
    await a.repo.addNote(kind: NoteKind.idea, day: day, body: '오답은 이유부터');
    await a.repo.setReview(day, '오전 집중이 좋았어요');
    await a.sync();
    expect(server.row('tasks', id)!['moved_from'], '2026-12-07');

    await b.sync();
    final s = await b.repo.load(readAt);
    expect(s.tasks.single.movedFrom, day);
    expect(s.tasks.single.onDay, DateTime(2026, 12, 8));
    expect(
      {for (final n in s.notes) n.kind: n.body},
      {NoteKind.event: '스터디', NoteKind.idea: '오답은 이유부터', NoteKind.review: '오전 집중이 좋았어요'},
    );
    final event = s.notes.firstWhere((n) => n.kind == NoteKind.event);
    expect((event.start, event.end), (DateTime(2026, 12, 7, 19), DateTime(2026, 12, 7, 21)));

    // 회고는 날마다 한 줄이라, B에서 고쳐도 A와 같은 줄이에요.
    b.now = DateTime(2026, 12, 7, 22);
    await b.repo.setReview(day, '저녁엔 졸렸어요');
    await b.repo.deleteNote(eventId);
    await b.sync();
    await a.sync();
    final onA = (await a.repo.load(readAt)).notes;
    expect([for (final n in onA) n.body], unorderedEquals(['오답은 이유부터', '저녁엔 졸렸어요']));
    expect(server.row('notes', eventId)!['body'], isNull, reason: '지운 기록의 내용은 서버에 남지 않아요');
  });

  test('줄이 많으면 나눠서 올리고 나눠서 받아요', () async {
    final law = await a.repo.addSubject(name: '행정법');
    for (var i = 0; i < 25; i++) {
      await a.repo.addTask(subjectId: law.id, title: '문제 $i', day: day);
    }
    final small = SyncEngine(a.db, server, clock: () => a.now, pageSize: 7, batchSize: 4);
    await small.sync(userId: _user);
    expect(server.tables['tasks']!.length, 25);

    final got = await SyncEngine(b.db, server, clock: () => b.now, pageSize: 7, batchSize: 4).sync(userId: _user);
    expect(got.pulled, 26);
    expect((await b.repo.load(readAt)).tasks, hasLength(25));
  });
}

const _user = 'user-1';

class _Phone {
  _Phone(this.server, this.now) {
    db = AppDatabase(NativeDatabase.memory());
    repo = StudyRepository(db, clock: () => now);
  }

  final FakeSyncRemote server;
  DateTime now;
  late final AppDatabase db;
  late final StudyRepository repo;

  Future<SyncResult> sync() => SyncEngine(db, server, clock: () => now).sync(userId: _user);
}
