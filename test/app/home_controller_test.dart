import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';

import '../support/fake_health_source.dart';

void main() {
  final now = DateTime(2026, 11, 28, 14, 10);
  final lastDay = DateTime(2026, 11, 28);

  HomeController make(FakeHealthSource source) => controllerWith(source, clock: () => now);

  test('처음에는 확인하는 중, 권한이 없으면 연결 안내', () async {
    final c = make(FakeHealthSource());
    expect(c.data.healthPrompt, '확인하는 중');
    await c.refresh();
    expect(c.data.healthPrompt, '건강 앱 연결');
    expect(c.data.healthPromptTappable, isTrue);
    expect(c.data.todayHealth.sleepMinutes, isNull);
  });

  test('연결하면 권한을 묻고 바로 읽어 와요', () async {
    final source = FakeHealthSource(samples: steadyLife(lastDay: lastDay));
    final c = make(source);
    await c.refresh();
    await c.connect();
    expect(source.requestCount, 1);
    expect(c.access, HealthAccess.granted);
    expect(c.data.healthPrompt, isNull);
    expect(c.data.todayHealth.sleepMinutes, 430);
    expect(c.data.condition.score, isNotNull);
  });

  test('Health Connect가 없으면 설치 화면을 열어요', () async {
    final source = FakeHealthSource(state: HealthAccess.needsInstall);
    final c = make(source);
    await c.refresh();
    expect(c.data.healthPrompt, 'Health Connect 설치');
    await c.connect();
    expect(source.installCount, 1);
    expect(source.requestCount, 0);
  });

  test('쓸 수 없는 기기에서는 눌러도 아무것도 안 해요', () async {
    final source = FakeHealthSource(state: HealthAccess.unsupported);
    final c = make(source);
    await c.refresh();
    expect(c.data.healthPrompt, '건강 앱 없음');
    expect(c.data.healthPromptTappable, isFalse);
    await c.connect();
    expect(source.requestCount + source.installCount, 0);
  });

  test('읽다가 실패하면 다시 불러오기, 전에 읽은 값이 있으면 그대로 둬요', () async {
    final source = FakeHealthSource(state: HealthAccess.granted)..readError = StateError('rate limit');
    final c = make(source);
    await c.refresh();
    expect(c.data.healthPrompt, '다시 불러오기');

    source
      ..readError = null
      ..samples = steadyLife(lastDay: lastDay);
    await c.refresh();
    expect(c.data.todayHealth.sleepMinutes, 430);

    source.readError = StateError('rate limit');
    await c.refresh();
    expect(c.data.healthPrompt, isNull);
    expect(c.data.todayHealth.sleepMinutes, 430);
  });

  test('읽는 중에 또 부르면 끝난 뒤 한 번 더 읽어서 마지막 상태를 보여 줘요', () async {
    final source = FakeHealthSource();
    final c = make(source);
    final first = c.refresh();
    source
      ..state = HealthAccess.granted
      ..samples = steadyLife(lastDay: lastDay);
    final second = c.refresh();
    await Future.wait([first, second]);
    expect(c.access, HealthAccess.granted);
    expect(c.data.todayHealth.sleepMinutes, 430);
  });

  test('미루기는 30분 뒤로 옮기고, 그날 23:59를 넘기지 않아요', () async {
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(FakeHealthSource(), clock: () => now, db: db);
    final repo = StudyRepository(db);
    final s = await repo.addSubject(name: '행정법');
    await repo.addTask(subjectId: s.id, title: '기출', day: lastDay, start: DateTime(2026, 11, 28, 16));
    await repo.addTask(subjectId: s.id, title: '늦은 복습', day: lastDay, start: DateTime(2026, 11, 28, 23, 45));
    await repo.addTask(subjectId: s.id, title: '시간 없음', day: lastDay);
    await c.refresh();
    String id(String title) => c.data.tasks.firstWhere((t) => t.title == title).id;
    DateTime? start(String title) => c.data.tasks.firstWhere((t) => t.title == title).start;

    await c.postponeTask(id('기출'));
    expect(start('기출'), DateTime(2026, 11, 28, 16, 30));
    await c.postponeTask(id('늦은 복습'));
    expect(start('늦은 복습'), DateTime(2026, 11, 28, 23, 59));
    // 이미 끝 시각이면 더 못 미뤄요. 시간 없는 할 일은 그대로예요.
    await c.postponeTask(id('늦은 복습'));
    expect(start('늦은 복습'), DateTime(2026, 11, 28, 23, 59));
    await c.postponeTask(id('시간 없음'));
    expect(start('시간 없음'), isNull);
  });
}
