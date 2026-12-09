import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/db/database.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/goal_nudge.dart';
import 'package:study_planner/domain/health_days.dart';

import '../support/fake_health_source.dart';

/// 6단계: 컨디션 제안으로 오늘 목표 바꾸기, 건강앱 연결 끊기.
void main() {
  final now = DateTime(2026, 11, 28, 14, 10);
  final today = DateTime(2026, 11, 28);

  late AppDatabase db;
  setUp(() => db = memoryDb());
  tearDown(() => db.close());

  Future<(HomeController, FakeHealthSource)> make(List<HealthSample> samples) async {
    final source = FakeHealthSource(state: HealthAccess.granted, samples: samples);
    final c = controllerWith(source, clock: () => now, db: db);
    addTearDown(c.dispose);
    final repo = StudyRepository(db);
    await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
    await repo.addSubject(name: '영어', dailyGoalMinutes: 60);
    await c.refresh();
    return (c, source);
  }

  test('컨디션이 좋으면 30분 늘리자고 하고, 받아들이면 오늘 목표만 과목 비율대로 늘어요', () async {
    final (c, _) = await make(lastNight(today, sleepMinutes: 645, hrv: 78));
    expect(c.data.condition.score, greaterThanOrEqualTo(goalNudgeUpFrom));
    expect(c.data.goalNudge, GoalNudge.up);
    expect(c.data.todayGoal, 180);

    await c.answerGoalNudge(accept: true);
    expect(c.data.goalNudge, isNull, reason: '하루에 한 번만 물어봐요');
    expect(c.data.todayGoal, 210);
    final law = c.data.subjects.firstWhere((s) => s.name == '행정법');
    expect(c.data.todayGoalOf(law), 140);
    expect(c.studyState.goalOn(today), 210);
    expect(c.studyState.goalOn(today.add(const Duration(days: 1))), 180, reason: '다음 날은 원래 목표');

    // 다시 열어도 답한 것은 남아요.
    final again = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 645, hrv: 78)),
      clock: () => now,
      db: db,
    );
    await again.refresh();
    expect(again.data.goalNudge, isNull);
    expect(again.data.todayGoal, 210);
  });

  test('지쳐 보이면 줄이자고 하고, 거절하면 그대로 두고 다시 묻지 않아요', () async {
    final (c, _) = await make(lastNight(today, sleepMinutes: 215, hrv: 26));
    expect(c.data.condition.score, lessThan(goalNudgeDownBelow));
    expect(c.data.goalNudge, GoalNudge.down);

    await c.answerGoalNudge(accept: false);
    expect(c.data.goalNudge, isNull);
    expect(c.data.todayGoal, 180);
    expect(c.studyState.goalAdjust[today], 0);
  });

  test('받아들여 줄이면 오늘 집중 목표가 줄고, 잰 시간은 그대로 쌓여요', () async {
    final (c, _) = await make(lastNight(today, sleepMinutes: 215, hrv: 26));
    await c.answerGoalNudge(accept: true);
    expect(c.data.todayGoal, 150);
    await c.startTimer(subjectId: c.data.subjects.first.id);
    final later = controllerWith(FakeHealthSource(), clock: () => now.add(const Duration(minutes: 75)), db: db);
    await later.refresh();
    expect(later.data.todayGoal, 150);
    expect(later.data.focusedMinutes, 75);
  });

  test('평소와 비슷하면 제안이 없어요', () async {
    final (c, _) = await make(steadyLife(lastDay: today));
    expect(c.data.condition.score, inInclusiveRange(goalNudgeDownBelow, goalNudgeUpFrom - 1));
    expect(c.data.goalNudge, isNull);
  });

  test('제안을 끄면 컨디션이 좋아도 묻지 않고, 다시 켜면 물어봐요', () async {
    final (c, _) = await make(lastNight(today, sleepMinutes: 645, hrv: 78));
    await c.setSuggestGoals(false);
    expect(c.studyState.suggestGoals, isFalse);
    expect(c.data.goalNudge, isNull);
    await c.setSuggestGoals(true);
    expect(c.data.goalNudge, GoalNudge.up);
  });

  test('건강 기록이 없으면 제안도 없어요', () async {
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db);
    await StudyRepository(db).addSubject(name: '행정법');
    await c.refresh();
    expect(c.data.goalNudge, isNull);
    await c.answerGoalNudge(accept: true);
    expect(c.studyState.goalAdjust, isEmpty);
  });

  test('건강앱 연결 끊기: 권한을 거두고 저장해 둔 요약도 지워요', () async {
    final (c, source) = await make(steadyLife(lastDay: today));
    expect(c.healthSnapshot, isNotNull);
    expect(await c.health.cached(now), isNotNull);

    final done = await c.disconnectHealth();
    expect(done, isTrue);
    expect(source.disconnectCount, 1);
    expect(c.access, HealthAccess.needsPermission);
    expect(c.healthSnapshot, isNull);
    expect(await c.health.cached(now), isNull);
    expect(c.data.healthPrompt, '건강 앱 연결');
  });

  test('건강 동의: 동의하면 권한을 묻고 기억해요, 연결을 끊으면 동의도 지워서 다시 물어봐요', () async {
    final source = FakeHealthSource(samples: steadyLife(lastDay: today));
    final c = controllerWith(source, clock: () => now, db: db);
    await c.refresh();
    expect(c.healthConsent, isFalse);

    await c.agreeToHealthAndConnect();
    expect(c.healthConsent, isTrue);
    expect(source.requestCount, 1);
    expect(c.access, HealthAccess.granted);
    expect(await StudyRepository(db).setting('health.consent'), '2026-11-28');

    await c.disconnectHealth();
    expect(c.healthConsent, isFalse);
  });
}
