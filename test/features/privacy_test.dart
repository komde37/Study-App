import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/launch_intent.dart';
import 'package:study_planner/data/health/health_source.dart';

import '../support/fake_health_source.dart';

/// 건강 기록 동의와 개인정보 처리 안내.
void main() {
  final now = DateTime(2026, 11, 28, 14, 10);

  void setUpView(WidgetTester tester, [Size size = const Size(360, 740)]) {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('동의 창에서 안내를 자세히 보고, 닫으면 동의하지 않은 채로 남아요', (tester) async {
    setUpView(tester);
    final source = FakeHealthSource();
    final c = controllerWith(source, clock: () => now);
    await tester.runAsync(() async {
      await c.study.addSubject(name: '행정법');
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('컨디션, 건강 앱 연결'));
    await tester.pumpAndSettle();
    expect(find.text('건강 기록 읽기 동의'), findsOneWidget);
    expect(find.bySemanticsLabel('읽는 것: 수면, 운동, 걸음, 심박 변이(HRV)'), findsOneWidget);

    await tester.tap(find.text('개인정보 처리 안내 자세히 보기'));
    await tester.pumpAndSettle();
    expect(find.text('개인정보 처리 안내'), findsOneWidget);
    expect(find.text('저장과 보관'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();

    // 동의 창을 그냥 닫으면 권한을 묻지 않아요.
    await tester.tapAt(const Offset(180, 40));
    await tester.pumpAndSettle();
    expect(find.text('건강 기록 읽기 동의'), findsNothing);
    expect(source.requestCount, 0);
    expect(c.healthConsent, isFalse);
  });

  testWidgets('건강 탭의 "기록은 폰 안에서만"을 누르면 안내가 열려요', (tester) async {
    setUpView(tester);
    final c = controllerWith(FakeHealthSource(state: HealthAccess.granted), clock: () => now);
    await tester.runAsync(() async {
      await c.study.addSubject(name: '행정법');
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('건강'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('기록은 폰 안에서만'));
    await tester.tap(find.text('기록은 폰 안에서만'));
    await tester.pumpAndSettle();
    expect(find.text('개인정보 처리 안내'), findsOneWidget);
    expect(find.text('읽는 건강 기록'), findsOneWidget);
  });

  testWidgets('Health Connect 권한 화면의 "개인정보 처리방침"으로 열리면 안내를 바로 보여 줘요', (tester) async {
    setUpView(tester);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(LaunchIntent.channel, (call) async {
      if (call.method == 'launchAction') return 'androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE';
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(LaunchIntent.channel, null));

    final c = controllerWith(FakeHealthSource(), clock: () => now);
    await tester.runAsync(() async {
      await c.study.addSubject(name: '행정법');
      await c.refresh();
    });
    await tester.pumpWidget(StudyPlannerApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('개인정보 처리 안내'), findsOneWidget);

    // 안내만 보려고 열린 거라 닫으면 앱도 닫아서 Health Connect로 돌아가요.
    final platformCalls = <String>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('개인정보 처리 안내'), findsNothing);
    expect(platformCalls, contains('SystemNavigator.pop'));

    // 앱이 켜진 채로 다시 열리면 안내만 보여 주고, 닫아도 앱은 그대로예요.
    platformCalls.clear();
    await messenger.handlePlatformMessage(
      LaunchIntent.channel.name,
      LaunchIntent.channel.codec.encodeMethodCall(
        const MethodCall('opened', 'android.intent.action.VIEW_PERMISSION_USAGE'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.text('개인정보 처리 안내'), findsOneWidget);
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(platformCalls, isNot(contains('SystemNavigator.pop')));
  });
}
