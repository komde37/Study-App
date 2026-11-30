import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';

import '../support/fake_health_source.dart';

/// 글자를 쓰는 창(할 일·과목·시험)을 연 채 키보드가 올라와도, 작은 폰·큰 글씨에서 넘치지 않고
/// 입력 칸과 저장 버튼에 닿을 수 있어요.
void main() {
  final today = DateTime(2026, 11, 28);
  setUpAll(() async {
    final bytes = File('assets/fonts/SpaceGrotesk-Variable.ttf').readAsBytesSync();
    await (FontLoader('SpaceGrotesk')..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
  });

  const variants = [
    (TargetPlatform.android, Size(360, 640), 1.3, 300.0),
    (TargetPlatform.iOS, Size(375, 667), 1.3, 336.0),
  ];
  // (어느 탭에서, 무엇을 눌러 여는지)
  const openers = [('홈', '할 일 추가'), ('목표', '과목 추가'), ('목표', '9급 공무원 D-112, 2027년 3월 20일, 고치기')];
  for (final (platform, size, scale, keyboard) in variants) {
    for (final (tab, opener) in openers) {
      testWidgets('${platform.name} $tab › "$opener": 키보드가 올라와도 넘치지 않고 저장까지 닿아요', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final db = memoryDb();
        addTearDown(db.close);
        final c = controllerWith(
          FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 500, hrv: 60)),
          clock: () => DateTime(2026, 11, 28, 14, 10),
          db: db,
        );
        await tester.runAsync(() async {
          final repo = StudyRepository(db);
          await repo.setExam('9급 공무원', DateTime(2027, 3, 20));
          await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
          await repo.addSubject(name: '영어', dailyGoalMinutes: 60);
          await c.refresh();
        });
        await tester.pumpWidget(StudyPlannerApp(controller: c));
        await tester.pumpAndSettle();
        if (tab != '홈') {
          await tester.tap(find.byTooltip(tab));
          await tester.pumpAndSettle();
        }
        final open = find.bySemanticsLabel(opener);
        await tester.ensureVisible(open);
        await tester.pumpAndSettle();
        await tester.tap(open);
        await tester.pumpAndSettle();

        // 첫 입력 칸을 누르고 키보드를 올려요.
        await tester.tap(find.byType(TextField).first);
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, '아주 길게 적은 이름 ' * 4);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 입력 칸은 키보드 위에 보여요.
        final field = tester.getRect(find.byType(TextField).first);
        expect(field.bottom, lessThanOrEqualTo(size.height - keyboard + 0.5), reason: '입력 칸이 키보드에 가려지지 않아요');

        // 저장 버튼까지 스크롤해서 닿을 수 있어요.
        final save = find.text('저장');
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        final r = tester.getRect(save);
        expect(r.bottom, lessThanOrEqualTo(size.height - keyboard + 0.5), reason: '저장 버튼이 키보드 위로 와요');
        for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
          if (!p.hasSize || !p.attached) continue;
          expect(
            p.size.height + 0.5,
            greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width)),
            reason: '잘린 글자: ${p.text.toPlainText()}',
          );
        }
        expect(tester.takeException(), isNull);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
