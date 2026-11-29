import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suheom_planner/data/app_database.dart';
import 'package:suheom_planner/data/planner_controller.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final now = DateTime(2026, 11, 28, 12);
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<PlannerController> open() async {
    final c = PlannerController(db, clock: () => now);
    await c.load();
    return c;
  }

  test('첫 실행에 과목·설정·예시 데이터를 한 번만 넣어요', () async {
    final c = await open();
    expect(c.subjects.map((s) => s.name), ['행정법', '영어', '국어', '한국사']);
    expect(c.todayTasks, hasLength(7));
    expect(c.hasSampleData, isTrue);
    expect(c.dailyGoalMinutes, 360);
    expect(c.examDate, DateTime(2027, 3, 20));
    expect(c.studiedTodayMinutes, 160);
    expect(c.focusWindow!.label, '14–16시');

    final again = await open();
    expect(again.todayTasks, hasLength(7));
  });

  test('할 일 체크와 추가는 다시 열어도 남아 있어요', () async {
    final c = await open();
    final target = c.todayTasks.firstWhere((t) => t.title == '판례 요약 30개');
    await c.toggleTask(target.id);
    await c.addTask(subjectId: 'eng', title: '듣기 1회', startMinute: 19 * 60, durationMinutes: 30);

    final reopened = await open();
    expect(reopened.todayTasks.firstWhere((t) => t.title == '판례 요약 30개').done, isTrue);
    expect(reopened.todayTasks.map((t) => t.title), contains('듣기 1회'));
  });

  test('타이머 기록이 오늘 공부 시간·과목 진행·주간 링에 반영돼요', () async {
    final c = await open();
    final before = c.subjectProgressToday['law']!;
    expect(await c.addFocusSession(subjectId: 'law', start: now, minutes: 60), isTrue);
    expect(c.studiedTodayMinutes, 220);
    expect(c.subjectProgressToday['law'], greaterThan(before));
    expect(c.thisWeekProgress[now.weekday - 1], closeTo(220 / 360, 1e-9));
    expect(await c.addFocusSession(subjectId: 'law', start: now, minutes: 0), isFalse);
  });

  test('예시 데이터를 지우면 예시만 사라지고 직접 넣은 건 남아요', () async {
    final c = await open();
    await c.addTask(subjectId: 'kor', title: '내가 넣은 할 일', startMinute: 600);
    await c.addFocusSession(subjectId: 'kor', start: now, minutes: 25);
    await c.clearSampleData();

    expect(c.hasSampleData, isFalse);
    expect(c.todayTasks.map((t) => t.title), ['내가 넣은 할 일']);
    expect(c.studiedTodayMinutes, 25);
    expect(c.subjects, hasLength(4));
  });

  test('시험일과 목표 시간을 바꿔요', () async {
    final c = await open();
    await c.setExamDate(DateTime(2027, 6, 1));
    await c.setDailyGoal(420);
    await c.setSubjectGoal('his', 30);
    final reopened = await open();
    expect(reopened.examDate, DateTime(2027, 6, 1));
    expect(reopened.dailyGoalMinutes, 420);
    expect(reopened.subjectById['his']!.goalMinutes, 30);
  });
}
