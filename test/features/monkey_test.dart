import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

/// 사람처럼 아무 데나 누르고, 끌고, 길게 누르고, 뒤로 가고, 시간을 흘려 봐요(같은 시드면 늘 같은 순서).
/// 애니메이션 도중 연타처럼 순서가 겹칠 때만 나는 오류를 찾아요.
void main() {
  final today = DateTime(2026, 11, 28);
  // 시드 15(iOS)는 고무줄 스크롤이 튕겨 돌아오는 중에 큰 제목이 배치 도중 다시 그리기를 요청하던 오류를 찾은 조합이에요.
  for (final (platform, seed) in [(TargetPlatform.iOS, 15), (TargetPlatform.android, 10)]) {
    testWidgets('아무 데나 누르고 끌고 뒤로 가고 시간이 흘러도 오류가 없어요(${platform.name}, 시드 $seed)', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      const size = Size(390, 844);
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 11, 28, 14, 10);
      final db = memoryDb();
      addTearDown(db.close);
      final c = controllerWith(
        FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 500, hrv: 60)),
        clock: () => now,
        db: db,
        calendar: FakeCalendarSource(
          events: [
            CalendarEvent(id: 'job', title: '알바', start: DateTime(2026, 11, 28, 18), end: DateTime(2026, 11, 28, 22)),
          ],
        ),
      );
      await tester.runAsync(() async {
        final repo = StudyRepository(db);
        await repo.setExam('9급', DateTime(2027, 3, 20));
        final law = await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
        final eng = await repo.addSubject(name: '영어', dailyGoalMinutes: 60);
        for (var i = 0; i < 5; i++) {
          await repo.addTask(
            subjectId: i.isEven ? law.id : eng.id,
            title: '할 일 $i',
            day: today,
            start: i < 3 ? DateTime(2026, 11, 28, 15 + i) : null,
          );
        }
        await c.refresh();
      });
      await tester.pumpWidget(StudyPlannerApp(controller: c));
      await tester.pumpAndSettle();
      final rnd = Random(seed);
      final log = <String>[];
      final problems = <String>[];
      for (var step = 0; step < 400; step++) {
        final p = Offset(rnd.nextDouble() * size.width, 40 + rnd.nextDouble() * (size.height - 40));
        final kind = rnd.nextInt(10);
        var what = "";
        try {
          if (kind < 5) {
            what = 'tap $p';
            await tester.tapAt(p);
          } else if (kind < 7) {
            final d = Offset((rnd.nextDouble() - 0.5) * 500, (rnd.nextDouble() - 0.5) * 500);
            what = 'drag $p by $d';
            await tester.dragFrom(p, d);
          } else if (kind < 8) {
            what = 'longpress $p';
            await tester.longPressAt(p);
          } else if (kind < 9) {
            what = 'back';
            await tester.binding.handlePopRoute();
          } else {
            what = 'time +${17 * (step % 5 + 1)}min';
            now = now.add(Duration(minutes: 17 * (step % 5 + 1)));
            await tester.pump(const Duration(minutes: 1));
          }
        } catch (e) {
          problems.add('#$step $what threw $e');
          what = 'x';
        }
        log.add(what);
        // 사람처럼 가끔은 기다리지 않고 바로 다음 동작
        final waitMs = rnd.nextBool() ? 16 : 400;
        for (var t = 0; t < waitMs; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        final err = tester.takeException();
        if (err != null) {
          problems.add('#$step after "$what": $err\n   recent: ${log.skip(max(0, log.length - 4)).join(' | ')}');
        }
      }
      // 열린 창 닫기
      for (var i = 0; i < 4; i++) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      debugDefaultTargetPlatformOverride = null;
      expect(problems, isEmpty, reason: problems.take(8).join('\n'));
    });
  }
}
