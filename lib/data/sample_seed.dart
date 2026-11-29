import 'package:drift/drift.dart';

import 'app_database.dart';

/// 첫 실행 때 넣는 과목, 설정, 예시 할 일·집중 기록.
/// 예시 할 일과 기록은 isSample로 표시해서 목표 화면에서 한 번에 지울 수 있어요.
Future<void> seedFirstRun(AppDatabase db, DateTime now) async {
  final today = DateTime(now.year, now.month, now.day);
  await db.batch((b) {
    b.insertAll(db.subjects, [
      SubjectsCompanion.insert(
        id: 'law',
        name: '행정법',
        color: 0xFF7C3AAE,
        dailyGoalMinutes: const Value(120),
        sortOrder: const Value(0),
      ),
      SubjectsCompanion.insert(
        id: 'eng',
        name: '영어',
        color: 0xFF2F5BD8,
        dailyGoalMinutes: const Value(90),
        sortOrder: const Value(1),
      ),
      SubjectsCompanion.insert(
        id: 'kor',
        name: '국어',
        color: 0xFFB4232A,
        dailyGoalMinutes: const Value(90),
        sortOrder: const Value(2),
      ),
      SubjectsCompanion.insert(
        id: 'his',
        name: '한국사',
        color: 0xFF111111,
        dailyGoalMinutes: const Value(60),
        sortOrder: const Value(3),
      ),
    ]);
    b.insertAll(db.settings, [
      SettingsCompanion.insert(key: 'examDate', value: '2027-03-20'),
      SettingsCompanion.insert(key: 'dailyGoalMinutes', value: '360'),
      SettingsCompanion.insert(key: 'sampleData', value: 'on'),
    ]);

    TasksCompanion task(
      String subject,
      String title,
      int start,
      int duration, {
      bool done = false,
    }) => TasksCompanion.insert(
      subjectId: subject,
      title: title,
      day: today,
      startMinute: start,
      durationMinutes: Value(duration),
      done: Value(done),
      isSample: const Value(true),
    );
    b.insertAll(db.tasks, [
      task('eng', '영어 단어 Day 23', 8 * 60, 40, done: true),
      task('kor', '문법 강의 7강', 10 * 60, 60, done: true),
      task('his', '근현대사 3강', 11 * 60, 60, done: true),
      task('law', '행정법 기출 2회독', 14 * 60, 90),
      task('law', '판례 요약 30개', 16 * 60, 60),
      task('eng', '독해 지문 5개', 22 * 60 + 30, 40),
      task('kor', '오답 정리', 23 * 60 + 10, 40),
    ]);

    FocusSessionsCompanion session(
      String subject,
      DateTime day,
      int hour,
      int minute,
      int minutes,
    ) => FocusSessionsCompanion.insert(
      subjectId: subject,
      start: DateTime(day.year, day.month, day.day, hour, minute),
      minutes: minutes,
      isSample: const Value(true),
    );

    // 오늘 끝낸 할 일 3개의 기록.
    b.insertAll(db.focusSessions, [
      session('eng', today, 8, 0, 40),
      session('kor', today, 10, 0, 60),
      session('his', today, 11, 0, 60),
    ]);

    // 지난 14일 기록. 14~16시에 집중이 몰리도록 만든 예시예요.
    const factors = [
      1.0,
      0.8,
      1.0,
      0.45,
      0.9,
      0.4,
      0.7,
      0.9,
      1.0,
      0.6,
      0.8,
      0.5,
      1.0,
      0.7,
    ];
    for (var d = 1; d <= factors.length; d++) {
      final day = DateTime(today.year, today.month, today.day - d);
      final f = factors[d - 1];
      int m(int base) => (base * f).round();
      b.insertAll(db.focusSessions, [
        session('law', day, 9, 0, m(60)),
        session('eng', day, 11, 0, m(60)),
        session('law', day, 14, 0, m(90)),
        session('kor', day, 15, 30, m(60)),
        session('his', day, 20, 0, m(60)),
      ]);
    }
  });
}
