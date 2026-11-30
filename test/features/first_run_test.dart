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

/// 처음 설치해서 여는 첫 설정 화면: 좁은 폰과 큰 글씨에서도 넘치거나 잘리지 않고,
/// 시험 이름·날짜·과목(긴 이름 포함)을 정해 시작하면 홈이 열려요.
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
    testWidgets('첫 설정을 끝까지 해도 넘침·잘린 글자·누를 수 없는 버튼이 없어요'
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
      expect(find.text('시험 준비를\n시작해요'), findsOneWidget);
      check('처음');

      await tester.enterText(find.byType(TextField).first, '국가직 9급 공무원 일반행정직 필기시험 1차 대비 최종');
      await tester.pump();
      check('시험 이름');

      await tester.tap(find.text('날짜 고르기'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('확인').last);
      await tester.pumpAndSettle();
      check('시험 날짜');
      expect(find.textContaining('D-'), findsWidgets);

      for (final name in ['국어', '영어', '한국사']) {
        await tester.ensureVisible(find.text(name));
        await tester.tap(find.text(name));
        await tester.pump();
      }
      await tester.enterText(find.byType(TextField).last, '행정법총론과각론심화과목이름스무자');
      await tester.pump();
      await tester.ensureVisible(find.byTooltip('과목 넣기'));
      await tester.tap(find.byTooltip('과목 넣기'));
      await tester.pumpAndSettle();
      check('과목 고르기');

      await tester.ensureVisible(find.text('시작하기'));
      await tester.tap(find.text('시작하기'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pumpAndSettle();
      expect(c.needsSetup, isFalse);
      expect(c.data.subjects.map((s) => s.name), contains('행정법총론과각론심화과목이름스무자'));
      expect(c.data.exam?.label, '국가직 9급 공무원 일반행정직 필기시험 1차 대비 최종');
      check('홈');

      handle.dispose();
      debugDefaultTargetPlatformOverride = null;
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}
