import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';

import '../support/fake_health_source.dart';

/// 처음 설치해서 열 때: 아무것도 묻지 않고 바로 홈이 열리고, 빈 홈에서 "빠르게 적기"로 첫 할 일을 적어요.
/// 좁은 폰과 큰 글씨에서도 넘치거나 잘리지 않아요.
void main() {
  setUpAll(() async {
    final bytes = File('assets/fonts/SpaceGrotesk-Variable.ttf').readAsBytesSync();
    await (FontLoader('SpaceGrotesk')..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
  });

  const variants = [
    (TargetPlatform.android, Size(360, 640), 1.3),
    (TargetPlatform.iOS, Size(375, 667), 1.3),
    (TargetPlatform.iOS, Size(393, 852), 1.0),
  ];
  for (final (platform, size, scale) in variants) {
    testWidgets('처음 열고 첫 할 일을 적을 때까지 넘침·잘린 글자·누를 수 없는 버튼이 없어요'
        '(${platform.name} ${size.width.toInt()}×${size.height.toInt()}, 글씨 $scale배)', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final handle = tester.ensureSemantics();
      final problems = <String>[];

      void check(String step) {
        final err = tester.takeException();
        if (err != null) problems.add('$step: $err');
        for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
          if (!p.hasSize || !p.attached) continue;
          if (p.size.height + 0.5 < p.getMaxIntrinsicHeight(p.size.width)) {
            problems.add('$step: 글자가 잘려요 "${p.text.toPlainText()}"');
          }
        }
        for (final node in find.semantics.byFlag(SemanticsFlag.isButton).evaluate()) {
          final data = node.getSemanticsData();
          if (data.flagsCollection.isEnabled == Tristate.isFalse) continue;
          if (!data.hasAction(SemanticsAction.tap)) problems.add('$step: "${node.label}" 버튼을 화면 읽기로 누를 수 없어요');
        }
      }

      final c = controllerWith(FakeHealthSource(), clock: () => DateTime(2026, 11, 28, 14, 10));
      await tester.runAsync(c.refresh);
      await tester.pumpWidget(StudyPlannerApp(controller: c));
      await tester.pumpAndSettle();
      expect(find.textContaining('시험'), findsNothing);
      expect(find.bySemanticsLabel('지금 할 일 없음, 오늘 할 일을 적어요'), findsOneWidget);
      check('처음');

      await tester.tap(find.bySemanticsLabel('지금 할 일 없음, 오늘 할 일을 적어요'));
      await tester.pumpAndSettle();
      check('빠르게 적기');

      const long = '분기 보고서 초안 마무리하고 팀 공유 폴더에 올린 뒤 회의 자료까지 정리하기';
      await tester.enterText(find.byType(TextField), long);
      await tester.pump();
      check('긴 할 일');

      await tester.ensureVisible(find.text('적기'));
      await tester.tap(find.text('적기'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pumpAndSettle();
      expect(c.data.tasks.single.title, long);
      expect(c.data.tasks.single.subjectId, isNull);
      check('홈');

      handle.dispose();
      debugDefaultTargetPlatformOverride = null;
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}
