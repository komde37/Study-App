import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';

import '../support/fake_health_source.dart';

/// 화면을 아래로 당기면 새로 읽어요. iOS는 고무줄처럼 늘어나는 스크롤, 안드로이드는 늘어나는 끝이라
/// 당기는 방식이 달라도 둘 다 새로 고침이 돼야 해요.
void main() {
  final today = DateTime(2026, 11, 28);

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final tab in ['홈', '캘린더', '건강']) {
      testWidgets('${platform.name} $tab: 아래로 당기면 캘린더와 건강 기록을 새로 읽어요', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        tester.view.physicalSize = const Size(390, 844) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final db = memoryDb();
        addTearDown(db.close);
        final calendar = FakeCalendarSource();
        final c = controllerWith(
          FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 500, hrv: 60)),
          clock: () => DateTime(2026, 11, 28, 14, 10),
          db: db,
          calendar: calendar,
        );
        await tester.runAsync(() async {
          await StudyRepository(db).addSubject(name: '영어');
          await c.refresh();
        });
        await tester.pumpWidget(StudyPlannerApp(controller: c));
        await tester.pumpAndSettle();
        if (tab != '홈') {
          await tester.tap(find.byTooltip(tab));
          await tester.pumpAndSettle();
        }
        final before = calendar.reads.length;

        final g = await tester.startGesture(const Offset(200, 260));
        for (var i = 0; i < 20; i++) {
          await g.moveBy(const Offset(0, 20));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await g.up();
        for (var i = 0; i < 20; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(calendar.reads.length, greaterThan(before), reason: '당겨서 새로 고침이 됐는지');
        expect(tester.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
