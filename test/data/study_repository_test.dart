import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/design/tokens.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

void main() {
  DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);
  late AppDatabase db;
  late StudyRepository repo;

  setUp(() {
    db = memoryDb();
    repo = StudyRepository(db);
  });
  tearDown(() => db.close());

  test('처음에는 비어 있어요', () async {
    final s = await repo.load(t(28, 9));
    expect(s.subjects, isEmpty);
    expect(s.tasks, isEmpty);
    expect(s.running, isNull);
    expect(s.accent, AccentColor.blue);
  });

  test('시험, 과목, 할 일을 저장하고 다시 읽어요', () async {
    await repo.setExam('9급 공무원', DateTime(2027, 3, 20));
    final law = await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
    final eng = await repo.addSubject(name: ' 영어 ');
    await repo.addTask(subjectId: law.id, title: '기출 2회독', day: DateTime(2026, 11, 28), start: t(28, 14));
    await repo.addTask(subjectId: eng.id, title: '단어', day: DateTime(2026, 11, 29));
    await repo.addTask(subjectId: eng.id, title: '다음 주', day: DateTime(2026, 11, 30));
    await repo.addTask(subjectId: eng.id, title: '다다음 주', day: DateTime(2026, 12, 7));

    final s = await repo.load(t(28, 9));
    expect(s.exam!.name, '9급 공무원');
    expect(s.exam!.date, DateTime(2027, 3, 20));
    expect(s.subjects.map((x) => x.name), ['행정법', '영어']);
    expect(s.subjects.map((x) => x.paletteIndex), [0, 1]);
    expect(s.dailyGoalMinutes, 180);
    // 이번 주와 다음 주(11월 23일~12월 6일) 할 일만.
    expect(s.tasks.map((x) => x.title), ['기출 2회독', '단어', '다음 주']);
    expect(s.tasks.first.start, t(28, 14));
  });

  test('칸이 받는 길이(UTF-16)를 넘는 글은 저장할 때 잘라요. 이모지 묶음 중간은 자르지 않아요', () async {
    // 👨‍👩‍👧는 보이는 글자 하나지만 Dart 길이로는 8이에요. 입력 칸(보이는 글자 60자)은 통과해도 표(60)는 넘어서,
    // 자르지 않으면 저장이 실패하고 적은 할 일이 사라져요.
    const family = '👨‍👩‍👧';
    final law = await repo.addSubject(name: '가' * 25);
    final id = await repo.addTask(title: family * 20, day: DateTime(2026, 11, 28));
    await repo.addNote(kind: NoteKind.note, day: DateTime(2026, 11, 28), body: '나' * 250);
    await repo.setReview(DateTime(2026, 11, 28), '🙂' * 150);
    await repo.setExam('🏳️‍🌈' * 40, DateTime(2027, 3, 20));
    var s = await repo.load(t(28, 9));
    expect(s.subjects.single.name, '가' * 20);
    expect(s.tasks.single.title, family * 7);
    expect(s.notes.map((n) => n.body), ['나' * 200, '🙂' * 100]);
    expect(s.exam!.name, '🏳️‍🌈' * 33);

    await repo.updateTask(s.tasks.single.copyWith(title: '라' * 70));
    await repo.updateSubject(Subject(id: law.id, name: '마' * 30, paletteIndex: 0, dailyGoalMinutes: 60));
    s = await repo.load(t(28, 9));
    expect(s.tasks.single.id, id);
    expect(s.tasks.single.title, '라' * 60);
    expect(s.subjects.single.name, '마' * 20);
  });

  test('할 일 체크, 고치기, 지우기', () async {
    final law = await repo.addSubject(name: '행정법');
    final id = await repo.addTask(subjectId: law.id, title: '판례', day: DateTime(2026, 11, 28));
    await repo.setTaskDone(id, true);
    var task = (await repo.load(t(28, 9))).tasks.single;
    expect(task.done, isTrue);

    await repo.updateTask(task.copyWith(title: '판례 30개', start: t(28, 15)));
    task = (await repo.load(t(28, 9))).tasks.single;
    expect(task.title, '판례 30개');
    expect(task.start, t(28, 15));

    await repo.deleteTask(id);
    expect((await repo.load(t(28, 9))).tasks, isEmpty);
  });

  test('분류를 지우면 분류는 숨기고, 할 일(한 일 · 안 한 일)과 기록은 "분류 없음"으로 남겨요', () async {
    final law = await repo.addSubject(name: '행정법');
    final done = await repo.addTask(subjectId: law.id, title: 'A', day: DateTime(2026, 11, 28));
    await repo.setTaskDone(done, true);
    await repo.addTask(subjectId: law.id, title: 'B', day: DateTime(2026, 11, 28));
    await repo.startTimer(subjectId: law.id, now: t(28, 9));
    await repo.stopTimer(t(28, 10));

    await repo.archiveSubject(law.id);
    final s = await repo.load(t(28, 11));
    expect(s.subjects, isEmpty);
    // 범용 일정 앱: 분류를 지웠다고 일정이 사라지면 안 돼요.
    expect([for (final x in s.tasks) (x.title, x.subjectId, x.done)], [('A', null, true), ('B', null, false)]);
    // 바뀐 할 일은 다른 폰에도 보내요.
    expect((await db.select(db.tasks).get()).every((x) => x.dirty), isTrue);
    expect(s.sessions, hasLength(1));
  });

  test('타이머: 새로 시작하면 재던 것은 멈추고, 1분 안 된 기록은 버려요', () async {
    final law = await repo.addSubject(name: '행정법');
    final eng = await repo.addSubject(name: '영어');
    await repo.startTimer(subjectId: law.id, now: t(28, 9));
    expect((await repo.load(t(28, 9, 30))).running!.subjectId, law.id);

    await repo.startTimer(subjectId: eng.id, now: t(28, 9, 50));
    var s = await repo.load(t(28, 10));
    expect(s.running!.subjectId, eng.id);
    expect(s.sessions.where((x) => !x.running).single.end, t(28, 9, 50));

    await repo.stopTimer(t(28, 9, 50).add(const Duration(seconds: 30)));
    s = await repo.load(t(28, 10));
    expect(s.running, isNull);
    expect(s.sessions, hasLength(1));
  });

  test('오래된 공부 기록은 읽지 않아요(28일과 이번 주만)', () async {
    final law = await repo.addSubject(name: '행정법');
    await repo.startTimer(subjectId: law.id, now: DateTime(2026, 10, 1, 9));
    await repo.stopTimer(DateTime(2026, 10, 1, 10));
    await repo.startTimer(subjectId: law.id, now: t(20, 9));
    await repo.stopTimer(t(20, 10));
    expect((await repo.load(t(28, 9))).sessions, hasLength(1));
  });

  test('포인트 색 저장', () async {
    await repo.setAccent(AccentColor.purple);
    expect((await repo.load(t(28, 9))).accent, AccentColor.purple);
  });

  test('3단계 데이터베이스(건강 기록만)에서 새 표를 만들며 올라와요', () async {
    final old = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE health_days (day TEXT NOT NULL PRIMARY KEY, sleep_minutes REAL, hrv REAL, '
            'steps_by_hour TEXT, workout_by_hour TEXT, fetched_at INTEGER NOT NULL)',
          );
          raw.execute("INSERT INTO health_days (day, sleep_minutes, fetched_at) VALUES ('2026-11-27', 400, 0)");
          raw.userVersion = 1;
        },
      ),
    );
    addTearDown(old.close);
    final r = StudyRepository(old);
    await r.addSubject(name: '국어');
    expect((await r.load(t(28, 9))).subjects.single.name, '국어');
    final kept = await old.customSelect('SELECT sleep_minutes FROM health_days').getSingle();
    expect(kept.read<double>('sleep_minutes'), 400);
  });

  test('일정 연결을 저장하고, 고치면 같이 바뀌고, 끊을 수 있어요', () async {
    final law = await repo.addSubject(name: '행정법');
    final link = EventLink(eventId: 'ev1', eventStart: t(28, 14), eventTitle: '학원 수업');
    final id = await repo.addTask(
      subjectId: law.id,
      title: '복습',
      day: DateTime(2026, 11, 28),
      start: t(28, 16),
      link: link,
    );
    var task = (await repo.load(t(28, 9))).tasks.single;
    expect(task.link!.eventId, 'ev1');
    expect(task.link!.eventStart, t(28, 14));
    expect(task.link!.eventTitle, '학원 수업');

    // 다음 날로 옮기면서 새 일정 시각을 적어요.
    await repo.updateTask(
      task.copyWith(
        day: DateTime(2026, 11, 29),
        start: t(29, 17),
        link: EventLink(eventId: 'ev1', eventStart: t(29, 15), eventTitle: '학원 수업'),
      ),
    );
    task = (await repo.load(t(28, 9))).tasks.single;
    expect(task.id, id);
    expect(task.onDay, DateTime(2026, 11, 29));
    expect(task.link!.eventStart, t(29, 15));

    await repo.updateTask(task.copyWith(clearLink: true));
    expect((await repo.load(t(28, 9))).tasks.single.link, isNull);
  });

  test('주를 넘어 할 일을 읽고(앱은 다음 주까지), 지운 분류의 할 일은 분류 없음으로 남아요', () async {
    final law = await repo.addSubject(name: '행정법');
    final eng = await repo.addSubject(name: '영어');
    // 11월 28일은 토요일. 이번 주는 11월 23일~29일이에요.
    await repo.addTask(subjectId: law.id, title: '이번 주', day: DateTime(2026, 11, 29));
    await repo.addTask(subjectId: law.id, title: '다음 주', day: DateTime(2026, 12, 1));
    await repo.addTask(subjectId: law.id, title: '너무 멀어요', day: DateTime(2026, 12, 9));
    await repo.addTask(subjectId: eng.id, title: '영어', day: DateTime(2026, 11, 30), start: t(30, 9));
    await repo.setTaskDone((await repo.tasksBetween(DateTime(2026, 11, 30), DateTime(2026, 11, 30))).single.id, true);
    await repo.archiveSubject(eng.id);

    final tasks = await repo.tasksBetween(DateTime(2026, 11, 28), DateTime(2026, 12, 4));
    expect([for (final x in tasks) x.title], unorderedEquals(['이번 주', '다음 주', '영어']));
    expect(tasks.firstWhere((x) => x.title == '영어').subjectId, isNull);
    // 앱은 이번 주와 다음 주(11월 23일~12월 6일) 할 일을 읽어요.
    expect((await repo.load(t(28, 9))).tasks.map((x) => x.title), unorderedEquals(['이번 주', '다음 주', '영어']));
  });

  test('설정 값을 저장하고 읽어요', () async {
    expect(await repo.setting('notify.asked'), isNull);
    await repo.setSetting('notify.asked', '1');
    await repo.setSetting('notify.asked', '2');
    expect(await repo.setting('notify.asked'), '2');
  });

  test('4단계 데이터베이스에서 할 일 표에 일정 칸을 더하며 올라와요', () async {
    final old = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE health_days (day TEXT NOT NULL PRIMARY KEY, sleep_minutes REAL, hrv REAL, '
            'steps_by_hour TEXT, workout_by_hour TEXT, fetched_at INTEGER NOT NULL)',
          );
          raw.execute('CREATE TABLE settings ("key" TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL)');
          raw.execute(
            'CREATE TABLE subjects (id TEXT NOT NULL PRIMARY KEY, name TEXT NOT NULL, palette_index INTEGER NOT NULL, '
            'daily_goal_minutes INTEGER NOT NULL, sort_order INTEGER NOT NULL, archived INTEGER NOT NULL DEFAULT 0)',
          );
          raw.execute(
            'CREATE TABLE tasks (id TEXT NOT NULL PRIMARY KEY, subject_id TEXT NOT NULL REFERENCES subjects (id), '
            'title TEXT NOT NULL, day TEXT NOT NULL, start INTEGER NULL, done INTEGER NOT NULL DEFAULT 0, '
            'linked_event_id TEXT NULL, created_at INTEGER NOT NULL)',
          );
          raw.execute(
            'CREATE TABLE study_sessions (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
            'subject_id TEXT NOT NULL REFERENCES subjects (id), task_id TEXT NULL, start INTEGER NOT NULL, end INTEGER NULL)',
          );
          raw.execute("INSERT INTO subjects VALUES ('law', '행정법', 0, 60, 0, 0)");
          raw.execute("INSERT INTO tasks VALUES ('t1', 'law', '기출', '2026-11-28', NULL, 0, NULL, 0)");
          raw.userVersion = 2;
        },
      ),
    );
    addTearDown(old.close);
    final r = StudyRepository(old);
    final task = (await r.load(t(28, 9))).tasks.single;
    expect(task.title, '기출');
    expect(task.link, isNull);
    await r.updateTask(
      task.copyWith(
        start: t(28, 16),
        link: EventLink(eventId: 'ev', eventStart: t(28, 14), eventTitle: '수업'),
      ),
    );
    expect((await r.load(t(28, 9))).tasks.single.link!.eventTitle, '수업');
  });

  test('컨디션 제안 답과 제안 켜기를 저장하고, 이번 주 답만 읽어요', () async {
    await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
    var s = await repo.load(t(28, 9));
    expect(s.suggestGoals, isTrue);
    expect(s.answeredNudgeOn(DateTime(2026, 11, 28)), isFalse);

    await repo.setGoalAdjust(DateTime(2026, 11, 28), 30);
    await repo.setGoalAdjust(DateTime(2026, 11, 27), 0);
    await repo.setGoalAdjust(DateTime(2026, 11, 20), -30); // 지난주
    await repo.setSuggestGoals(false);
    s = await repo.load(t(28, 9));
    expect(s.goalAdjust, {DateTime(2026, 11, 28): 30, DateTime(2026, 11, 27): 0});
    expect(s.goalOn(DateTime(2026, 11, 28)), 150);
    expect(s.goalOn(DateTime(2026, 11, 27)), 120);
    expect(s.answeredNudgeOn(DateTime(2026, 11, 27)), isTrue);
    expect(s.suggestGoals, isFalse);
  });

  test('줄인 목표는 0분 아래로 내려가지 않아요', () async {
    await repo.addSubject(name: '영어', dailyGoalMinutes: 20);
    await repo.setGoalAdjust(DateTime(2026, 11, 28), -30);
    final s = await repo.load(t(28, 9));
    expect(s.goalOn(DateTime(2026, 11, 28)), 0);
  });
}
