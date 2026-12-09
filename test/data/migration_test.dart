import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';

/// 예전 판 앱을 쓰던 폰에 새 앱을 덮어 깔았을 때, 데이터베이스가 새 판으로 바뀌고 기록이 남는지 봐요.
///
/// 새 판 파일을 만든 뒤, 다시 열 때 예전 판 모양으로 되돌려 놓고(열을 지우거나 표를 지우고 판 번호를 낮춰요)
/// 앱이 그 파일을 여는 순간 옮기는 코드가 도는지 확인해요.
void main() {
  late Directory dir;
  late File file;
  final today = DateTime(2026, 11, 28);

  setUp(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    dir = Directory.systemTemp.createTempSync('migration_test');
    file = File('${dir.path}/study_planner.sqlite');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<void> createCurrent() async {
    final db = AppDatabase(NativeDatabase(file));
    await db.customSelect('SELECT 1').get();
    await db.close();
  }

  /// 7판(할 일 상태: 보류 · 제외)을 6판 모양으로 돌려요.
  void undoV7(dynamic raw) => raw.execute('ALTER TABLE tasks DROP COLUMN state');

  /// 6판(분류를 고르지 않아도 됨)을 5판 모양으로 돌려요: 분류(subject_id)가 꼭 있어야 하는 표로 바꿔요.
  /// 아래 CREATE 문은 5판 앱이 만들던 그대로예요.
  void undoV6(dynamic raw) {
    raw
      ..execute('DROP TABLE tasks')
      ..execute(
        'CREATE TABLE "tasks" ("id" TEXT NOT NULL, "subject_id" TEXT NOT NULL REFERENCES subjects (id), "title" TEXT NOT NULL, "day" TEXT NOT NULL, "start" INTEGER NULL, "done" INTEGER NOT NULL DEFAULT 0 CHECK ("done" IN (0, 1)), "linked_event_id" TEXT NULL, "linked_event_start" INTEGER NULL, "linked_event_title" TEXT NULL, "moved_from" TEXT NULL, "created_at" INTEGER NOT NULL, "updated_at" INTEGER NOT NULL DEFAULT 0, "dirty" INTEGER NOT NULL DEFAULT 1 CHECK ("dirty" IN (0, 1)), PRIMARY KEY ("id"))',
      )
      ..execute('DROP INDEX study_sessions_uid')
      ..execute('DROP TABLE study_sessions')
      ..execute(
        'CREATE TABLE "study_sessions" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, "subject_id" TEXT NOT NULL REFERENCES subjects (id), "task_id" TEXT NULL, "start" INTEGER NOT NULL, "end" INTEGER NULL, "uid" TEXT NOT NULL DEFAULT \'\', "updated_at" INTEGER NOT NULL DEFAULT 0, "dirty" INTEGER NOT NULL DEFAULT 1 CHECK ("dirty" IN (0, 1)))',
      )
      ..execute('CREATE UNIQUE INDEX study_sessions_uid ON study_sessions (uid)');
  }

  /// 5판(연기한 날, 빠른 기록)에서 생긴 것을 지워 4판 모양으로 돌려요.
  void undoV5(dynamic raw) {
    raw
      ..execute('DROP TABLE notes')
      ..execute('ALTER TABLE tasks DROP COLUMN moved_from');
  }

  /// 4판(계정 동기화)에서 생긴 것을 지워 3판 모양으로 돌려요.
  void undoV4(dynamic raw) {
    raw
      ..execute('DROP INDEX study_sessions_uid')
      ..execute('DROP TABLE tombstones');
    for (final table in ['settings', 'subjects', 'tasks', 'study_sessions']) {
      raw
        ..execute('ALTER TABLE $table DROP COLUMN updated_at')
        ..execute('ALTER TABLE $table DROP COLUMN dirty');
    }
    raw.execute('ALTER TABLE study_sessions DROP COLUMN uid');
  }

  /// drift가 시각을 저장하는 방식(초)으로 11월 28일 [hour]시.
  int secs(int hour) => DateTime(2026, 11, 28, hour).millisecondsSinceEpoch ~/ 1000;

  Future<int> userVersion(AppDatabase db) =>
      db.customSelect('PRAGMA user_version').map((r) => r.read<int>('user_version')).getSingle();

  test('6판 → 7판: 할 일이 그대로 남고(진행 중), 보류 · 제외를 저장할 수 있어요', () async {
    await createCurrent();
    final db = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          if (raw.userVersion != 7) return;
          undoV7(raw);
          raw
            ..execute(
              "INSERT INTO tasks (id, subject_id, title, day, start, done, moved_from, created_at, updated_at, dirty) "
              "VALUES ('t1', NULL, '보고서 초안', '2026-11-28', ${secs(16)}, 0, NULL, 0, 7, 0), "
              "('t2', NULL, '장보기', '2026-11-28', NULL, 1, NULL, 0, 7, 0)",
            )
            ..userVersion = 6;
        },
      ),
    );
    addTearDown(db.close);
    final repo = StudyRepository(db);

    final before = await repo.load(DateTime(2026, 11, 28, 14));
    expect(before.tasks.map((t) => (t.title, t.state)), [('보고서 초안', TaskState.open), ('장보기', TaskState.open)]);
    expect(before.held, isEmpty);
    // 판이 바뀌었다고 서버에 다시 올리지 않아요.
    expect((await db.select(db.tasks).get()).every((r) => !r.dirty), isTrue);

    await repo.updateTask(before.tasks.first.copyWith(state: TaskState.held));
    final after = await repo.load(DateTime(2026, 11, 28, 14));
    expect(after.held.single.title, '보고서 초안');
    expect(after.tasks.single.title, '장보기');
    expect(await userVersion(db), 7);
  });

  test('5판(분류가 꼭 있어야 하던 때) → 7판: 할 일과 타이머 기록이 남고, 분류 없이도 적을 수 있어요', () async {
    await createCurrent();
    final db = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          if (raw.userVersion != 7) return;
          undoV7(raw);
          undoV6(raw);
          raw
            ..execute(
              "INSERT INTO subjects (id, name, palette_index, daily_goal_minutes, sort_order, archived, updated_at, dirty) "
              "VALUES ('law', '행정법', 0, 120, 0, 0, 7, 0)",
            )
            ..execute(
              "INSERT INTO tasks (id, subject_id, title, day, start, done, moved_from, created_at, updated_at, dirty) "
              "VALUES ('t1', 'law', '기출 2회독', '2026-11-28', ${secs(16)}, 0, '2026-11-27', 0, 7, 0)",
            )
            ..execute(
              "INSERT INTO study_sessions (subject_id, task_id, start, \"end\", uid, updated_at, dirty) "
              "VALUES ('law', 't1', ${secs(9)}, ${secs(10)}, 'u-1', 7, 0)",
            )
            ..userVersion = 5;
        },
      ),
    );
    addTearDown(db.close);
    final repo = StudyRepository(db);

    final before = await repo.load(DateTime(2026, 11, 28, 14));
    expect(before.tasks.single.title, '기출 2회독');
    expect(before.tasks.single.subjectId, 'law');
    expect(before.tasks.single.movedFrom, DateTime(2026, 11, 27));
    expect(before.sessions.single.end, DateTime(2026, 11, 28, 10));
    // 판이 바뀌었다고 서버에 다시 올리지 않아요.
    expect((await db.select(db.tasks).getSingle()).dirty, isFalse);
    expect((await db.select(db.studySessions).getSingle()).uid, 'u-1');

    await repo.addTask(title: '장보기', day: today);
    await repo.startTimer(now: DateTime(2026, 11, 28, 13));
    await repo.stopTimer(DateTime(2026, 11, 28, 13, 20));
    final after = await repo.load(DateTime(2026, 11, 28, 14));
    expect(after.tasks.map((t) => t.title), containsAll(['기출 2회독', '장보기']));
    expect(after.tasks.firstWhere((t) => t.title == '장보기').subjectId, isNull);
    expect(after.sessions.where((s) => s.subjectId == null).single.end, DateTime(2026, 11, 28, 13, 20));
    // 타이머 기록의 전역 ID는 표를 다시 만든 뒤에도 겹칠 수 없어요.
    await expectLater(
      db.customStatement("INSERT INTO study_sessions (start, uid) VALUES (${secs(11)}, 'u-1')"),
      throwsA(anything),
    );
    expect(await userVersion(db), 7);
  });

  test('4판(동기화) → 7판: 할 일이 남고, 연기한 날과 빠른 기록을 저장할 수 있어요', () async {
    await createCurrent();
    final db = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          if (raw.userVersion != 7) return;
          undoV7(raw);
          undoV6(raw);
          undoV5(raw);
          raw
            ..execute(
              "INSERT INTO subjects (id, name, palette_index, daily_goal_minutes, sort_order, archived, updated_at, dirty) "
              "VALUES ('law', '행정법', 0, 120, 0, 0, 7, 0)",
            )
            ..execute(
              "INSERT INTO tasks (id, subject_id, title, day, start, done, created_at, updated_at, dirty) "
              "VALUES ('t1', 'law', '기출 2회독', '2026-11-27', ${secs(16) - 86400}, 0, 0, 7, 0)",
            )
            ..userVersion = 4;
        },
      ),
    );
    addTearDown(db.close);
    final repo = StudyRepository(db);

    final before = await repo.load(DateTime(2026, 11, 28, 14));
    final task = before.tasks.single;
    expect(task.movedFrom, isNull);
    // 이미 서버에 올린 줄은 그대로 "올린 것"이에요(판이 바뀌었다고 다시 올리지 않아요).
    expect((await db.select(db.tasks).getSingle()).dirty, isFalse);

    await repo.updateTask(task.moveTo(day: today, start: DateTime(2026, 11, 28, 16)));
    final after = await repo.load(DateTime(2026, 11, 28, 14));
    expect(after.tasks.single.movedFrom, DateTime(2026, 11, 27));
    expect(after.tasks.single.onDay, today);

    await repo.addNote(kind: NoteKind.idea, day: today, body: '오답은 이유부터');
    expect((await repo.load(DateTime(2026, 11, 28, 14))).notes.single.body, '오답은 이유부터');
    expect(await userVersion(db), 7);
  });

  test('3판(동기화 전) → 7판: 기록이 남고, 타이머 기록마다 겹치지 않는 전역 ID가 생겨요', () async {
    await createCurrent();
    final db = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          if (raw.userVersion != 7) return;
          undoV7(raw);
          undoV6(raw);
          undoV5(raw);
          undoV4(raw);
          raw
            ..execute(
              "INSERT INTO settings (\"key\", value) VALUES ('exam.name', '9급 공무원'), ('exam.date', '2027-04-05')",
            )
            ..execute(
              "INSERT INTO subjects (id, name, palette_index, daily_goal_minutes, sort_order, archived) "
              "VALUES ('law', '행정법', 0, 120, 0, 0)",
            )
            ..execute(
              "INSERT INTO tasks (id, subject_id, title, day, start, done, linked_event_id, linked_event_start, "
              "linked_event_title, created_at) VALUES ('t1', 'law', '기출 2회독', '2026-11-28', NULL, 0, NULL, NULL, NULL, 0)",
            )
            ..execute(
              'INSERT INTO study_sessions (subject_id, task_id, start, "end") VALUES '
              "('law', NULL, ${secs(9)}, ${secs(10)}), ('law', NULL, ${secs(11)}, ${secs(12)})",
            )
            ..userVersion = 3;
        },
      ),
    );
    addTearDown(db.close);

    final state = await StudyRepository(db).load(DateTime(2026, 11, 28, 14));
    expect(state.exam!.name, '9급 공무원');
    expect(state.tasks.single.title, '기출 2회독');
    expect(state.sessions, hasLength(2));

    final sessions = await db.select(db.studySessions).get();
    final uids = {for (final s in sessions) s.uid};
    expect(uids, hasLength(2), reason: '두 기록의 전역 ID가 달라야 해요');
    expect(uids.every((u) => u.length == 20), isTrue);
    // 예전 기록은 아직 서버에 없으니 올릴 것으로 표시돼 있어요.
    expect(sessions.every((s) => s.dirty && s.updatedAt == 0), isTrue);
    expect((await db.select(db.tasks).getSingle()).dirty, isTrue);
    expect(await db.select(db.tombstones).get(), isEmpty);
    expect(await db.select(db.notes).get(), isEmpty);
    expect(await userVersion(db), 7);
  });

  test('2판(할 일에 일정 ID만 있던 때) → 7판: 할 일이 남고, 일정 연결을 저장할 수 있어요', () async {
    await createCurrent();
    final db = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          if (raw.userVersion != 7) return;
          undoV7(raw);
          undoV6(raw);
          undoV5(raw);
          undoV4(raw);
          raw
            ..execute('ALTER TABLE tasks DROP COLUMN linked_event_start')
            ..execute('ALTER TABLE tasks DROP COLUMN linked_event_title')
            ..execute(
              "INSERT INTO subjects (id, name, palette_index, daily_goal_minutes, sort_order, archived) "
              "VALUES ('law', '행정법', 0, 120, 0, 0)",
            )
            ..execute(
              "INSERT INTO tasks (id, subject_id, title, day, start, done, linked_event_id, created_at) "
              "VALUES ('t1', 'law', '기출 2회독', '2026-11-28', NULL, 0, NULL, 0)",
            )
            ..userVersion = 2;
        },
      ),
    );
    addTearDown(db.close);
    final repo = StudyRepository(db);

    final before = await repo.load(DateTime(2026, 11, 28, 14));
    expect(before.tasks.single.title, '기출 2회독');

    // 3판에서 생긴 열(일정 시작 시각, 제목)에 쓸 수 있어요.
    final event = CalendarEvent(
      id: 'ev1',
      title: '학원 수업',
      start: DateTime(2026, 11, 28, 18),
      end: DateTime(2026, 11, 28, 20),
    );
    await repo.addTask(
      subjectId: 'law',
      title: '판례 요약',
      day: today,
      start: DateTime(2026, 11, 28, 17, 30),
      link: EventLink.to(event),
    );
    final after = await repo.load(DateTime(2026, 11, 28, 14));
    final linked = after.tasks.firstWhere((t) => t.title == '판례 요약').link!;
    expect(linked.eventStart, DateTime(2026, 11, 28, 18));
    expect(linked.eventTitle, '학원 수업');
    expect(await userVersion(db), 7);
  });

  test('1판(건강 기록만 있던 때) → 7판: 할 일 표가 새로 생기고 건강 기록은 그대로예요', () async {
    await createCurrent();
    final db = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          if (raw.userVersion != 7) return;
          raw
            ..execute('DROP TABLE notes')
            ..execute('DROP TABLE tombstones')
            ..execute('DROP TABLE study_sessions')
            ..execute('DROP TABLE tasks')
            ..execute('DROP TABLE subjects')
            ..execute('DROP TABLE settings')
            ..execute(
              "INSERT INTO health_days (day, sleep_minutes, hrv, steps_by_hour, workout_by_hour, fetched_at) "
              "VALUES ('2026-11-27', 430, 52, NULL, NULL, 0)",
            )
            ..userVersion = 1;
        },
      ),
    );
    addTearDown(db.close);
    final repo = StudyRepository(db);

    final state = await repo.load(DateTime(2026, 11, 28, 14));
    expect(state.subjects, isEmpty);
    expect(state.tasks, isEmpty);
    final subject = await repo.addSubject(name: '영어');
    await repo.addTask(subjectId: subject.id, title: '단어 Day 23', day: today);
    await repo.startTimer(subjectId: subject.id, now: DateTime(2026, 11, 28, 9));
    await repo.stopTimer(DateTime(2026, 11, 28, 9, 30));
    final loaded = await repo.load(DateTime(2026, 11, 28, 14));
    expect(loaded.tasks.single.title, '단어 Day 23');
    expect(loaded.sessions.single.end, DateTime(2026, 11, 28, 9, 30));

    final health = await db.select(db.healthDays).get();
    expect(health.single.sleepMinutes, 430);
    expect(await userVersion(db), 7);
  });
}
