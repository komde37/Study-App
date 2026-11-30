import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

/// 시스템 글씨 크기를 키운 폰(앱은 1.3배까지 따라가요)에서 좁은 화면(360)을 봐요.
///
/// 테스트 글꼴은 글자마다 정사각형이라 한글 폭은 실제와 비슷하지만 숫자는 훨씬 넓어요.
/// 그래서 앱에 넣은 숫자 글꼴(Space Grotesk)은 실제 파일을 읽어서 써요.
void main() {
  final today = DateTime(2026, 11, 28);

  setUpAll(() async {
    final bytes = File('assets/fonts/SpaceGrotesk-Variable.ttf').readAsBytesSync();
    await (FontLoader('SpaceGrotesk')..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
  });

  /// 칸 높이에 눌려 줄 중간이 잘린 글. 말줄임하는 글(maxLines)은 그 줄 수까지의 높이와 비교해요.
  List<String> clipped(WidgetTester tester) => [
    for (final p in tester.allRenderObjects.whereType<RenderParagraph>())
      if (p.hasSize && p.size.height + 0.5 < p.getMaxIntrinsicHeight(p.size.width)) p.text.toPlainText(),
  ];

  testWidgets('큰 글씨(1.3배)에서도 다섯 탭의 글이 넘치거나 아래가 잘리지 않아요', (tester) async {
    tester.view.physicalSize = const Size(360, 740) * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 645, hrv: 78)),
      clock: () => DateTime(2026, 11, 28, 14, 10),
      db: db,
      calendar: FakeCalendarSource(
        events: [
          CalendarEvent(id: 'ev1', title: '학원 수업', start: DateTime(2026, 11, 28, 18), end: DateTime(2026, 11, 28, 20)),
          CalendarEvent(
            id: 'ev2',
            title: '아주 긴 이름의 학원 수업과 스터디 모임',
            start: DateTime(2026, 11, 28, 20, 30),
            end: DateTime(2026, 11, 28, 22),
          ),
        ],
      ),
    );
    await tester.runAsync(() async {
      final repo = StudyRepository(db);
      await repo.setExam('9급', DateTime(2027, 3, 20));
      final law = await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
      final eng = await repo.addSubject(name: '영어', dailyGoalMinutes: 60);
      await repo.addTask(subjectId: law.id, title: '기출 2회독', day: today, start: DateTime(2026, 11, 28, 16));
      await repo.addTask(subjectId: law.id, title: '단어 Day 23', day: today);
      await repo.addTask(subjectId: eng.id, title: '아주 길게 적은 할 일 제목 기출 문제 풀이와 오답 정리', day: today);
      await repo.startTimer(subjectId: eng.id, now: DateTime(2026, 11, 28, 9));
      await repo.stopTimer(DateTime(2026, 11, 28, 10, 20));
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '홈');
    expect(clipped(tester), isEmpty, reason: '홈');

    for (final tab in ['캘린더', '타이머', '건강', '목표']) {
      await tester.tap(find.byTooltip(tab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
      expect(clipped(tester), isEmpty, reason: tab);
    }
  });
}
