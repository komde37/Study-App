import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';

import '../support/fake_health_source.dart';

/// 타이머를 켜 두고 오래 공부할 때 배터리를 아끼려고, 시계 숫자가 매초 굴러가는 동안
/// 다른 타일은 다시 그리지 않는지 봐요(바뀌는 숫자 부분만 다시 그려요).
void main() {
  final today = DateTime(2026, 11, 28);

  for (final (tab, steady) in [('홈', '오늘 일정'), ('타이머', '오늘 기록')]) {
    testWidgets('$tab: 시계가 굴러가는 동안 "$steady" 타일은 다시 그리지 않아요', (tester) async {
      tester.view.physicalSize = const Size(390, 844) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      var now = DateTime(2026, 11, 28, 14, 10);
      final db = memoryDb();
      addTearDown(db.close);
      final c = controllerWith(
        FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 500, hrv: 60)),
        clock: () => now,
        db: db,
      );
      await tester.runAsync(() async {
        final repo = StudyRepository(db);
        final law = await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
        await repo.addTask(subjectId: law.id, title: '기출', day: today, start: DateTime(2026, 11, 28, 16));
        await repo.startTimer(subjectId: law.id, now: DateTime(2026, 11, 28, 9));
        await repo.stopTimer(DateTime(2026, 11, 28, 9, 30));
        await repo.startTimer(subjectId: law.id, now: DateTime(2026, 11, 28, 13, 50));
        await c.refresh();
      });
      await tester.pumpWidget(StudyPlannerApp(controller: c));
      await tester.pumpAndSettle();
      if (tab != '홈') {
        await tester.tap(find.byTooltip(tab));
        await tester.pumpAndSettle();
      }
      expect(find.text(steady), findsOneWidget);

      var steadyPaints = 0;
      var clockPaints = 0;
      var allPaints = 0;
      debugProfilePaintsEnabled = true;
      debugOnProfilePaint = (ro) {
        allPaints++;
        if (ro is! RenderParagraph) return;
        final text = ro.text.toPlainText();
        if (text == steady) steadyPaints++;
        if (RegExp(r'^\d$').hasMatch(text)) clockPaints++;
      };
      addTearDown(() {
        debugProfilePaintsEnabled = false;
        debugOnProfilePaint = null;
      });
      for (var s = 0; s < 3; s++) {
        now = now.add(const Duration(seconds: 1));
        for (var i = 0; i < 63; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
      expect(clockPaints, greaterThan(0), reason: '시계는 굴러가요');
      expect(steadyPaints, 0, reason: '시계 말고 다른 타일은 다시 그리지 않아요');
      // 3초 동안 그린 것 전체. 지금은 약 600~1000번이고, 탭 껍데기가 매 프레임 다시 배치되면 약 7000번이에요.
      expect(allPaints, lessThan(2500), reason: '굴러가는 숫자 말고는 거의 다시 그리지 않아요');

      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('페이지를 넘기는 동안 탭 바는 캡슐과 아이콘만 다시 그려요', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 500, hrv: 60)),
      clock: () => DateTime(2026, 11, 28, 14, 10),
      db: db,
    );
    await tester.runAsync(() async {
      final repo = StudyRepository(db);
      final law = await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
      await repo.addTask(subjectId: law.id, title: '기출', day: today, start: DateTime(2026, 11, 28, 16));
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    var tabBarWrappers = 0;
    var allPaints = 0;
    debugProfilePaintsEnabled = true;
    debugOnProfilePaint = (ro) {
      allPaints++;
      // 탭 버튼을 감싼 말풍선(Tooltip)은 넘기는 동안 바뀌지 않아요.
      if ((ro.debugCreator?.toString() ?? '').startsWith('Tooltip')) tabBarWrappers++;
    };
    addTearDown(() {
      debugProfilePaintsEnabled = false;
      debugOnProfilePaint = null;
    });
    final g = await tester.startGesture(const Offset(350, 400));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(-12, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tabBarWrappers, 0, reason: '버튼 틀은 그대로 두고 캡슐·아이콘만 다시 그려요');
    // 지금은 약 1,000~1,500번이고, 탭 바 전체를 매 프레임 다시 그리면 6,000번이 넘어요.
    expect(allPaints, lessThan(3500));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('키보드가 올라오는 동안 뒤에 있는 탭 화면들은 다시 만들지 않아요', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(FakeHealthSource(), clock: () => DateTime(2026, 11, 28, 14, 10), db: db);
    await tester.runAsync(() async {
      await StudyRepository(db).addSubject(name: '영어');
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    var screenBuilds = 0;
    debugOnRebuildDirtyWidget = (e, _) {
      final name = e.widget.runtimeType.toString();
      if (name == 'HomeScreen' || name == 'TimerScreen' || name == 'GoalScreen') screenBuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    // iOS 키보드처럼 높이가 프레임마다 조금씩 바뀌어요.
    for (var h = 0.0; h <= 300; h += 30) {
      tester.view.viewInsets = FakeViewPadding(bottom: h * 3);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(screenBuilds, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
