import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/design/tokens.dart';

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
    expect(s.isEmpty, isTrue);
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

    final s = await repo.load(t(28, 9));
    expect(s.exam!.name, '9급 공무원');
    expect(s.exam!.date, DateTime(2027, 3, 20));
    expect(s.subjects.map((x) => x.name), ['행정법', '영어']);
    expect(s.subjects.map((x) => x.paletteIndex), [0, 1]);
    expect(s.dailyGoalMinutes, 180);
    // 이번 주(23~29일) 할 일만.
    expect(s.tasks.map((x) => x.title), ['기출 2회독', '단어']);
    expect(s.tasks.first.start, t(28, 14));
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

  test('과목을 지우면 숨기고, 안 한 할 일은 지우고 한 일과 기록은 남겨요', () async {
    final law = await repo.addSubject(name: '행정법');
    final done = await repo.addTask(subjectId: law.id, title: 'A', day: DateTime(2026, 11, 28));
    await repo.setTaskDone(done, true);
    await repo.addTask(subjectId: law.id, title: 'B', day: DateTime(2026, 11, 28));
    await repo.startTimer(subjectId: law.id, now: t(28, 9));
    await repo.stopTimer(t(28, 10));

    await repo.archiveSubject(law.id);
    final s = await repo.load(t(28, 11));
    expect(s.subjects, isEmpty);
    // 숨긴 과목의 할 일은 화면에 안 보이지만, 한 일은 데이터베이스에 남아요.
    expect(s.tasks, isEmpty);
    expect((await db.select(db.tasks).get()).map((x) => x.title), ['A']);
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
}
