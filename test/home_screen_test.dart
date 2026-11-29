import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:suheom_planner/app/app.dart';
import 'package:suheom_planner/design/tokens.dart';

void main() {
  setUp(() => AppText.useGoogleFonts = false);

  Future<void> pumpHome(WidgetTester tester, DateTime now) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SuheomPlannerApp(now: now));
    await tester.pump();
  }

  testWidgets('홈 화면이 시안의 타일을 그려요', (tester) async {
    await pumpHome(tester, DateTime(2026, 11, 28, 12));

    expect(find.text('11월 28일 토요일'), findsOneWidget);
    expect(find.text('D-112'), findsOneWidget);
    expect(find.text('컨디션'), findsOneWidget);
    expect(find.text('82'), findsOneWidget);
    expect(find.text('평소보다 좋아요'), findsOneWidget);
    expect(find.text('행정법 기출 2회독'), findsWidgets);
    expect(find.text('14:00'), findsOneWidget);
    expect(find.text('14–16시'), findsOneWidget);
    expect(find.text('3/7'), findsOneWidget);
    // 제어센터식 건강 모듈
    expect(find.text('7:10'), findsOneWidget);
    expect(find.text('35분'), findsOneWidget);
    expect(find.text('6.2k'), findsOneWidget);
    expect(find.text('좋음'), findsOneWidget);
    expect(find.text('예시 데이터'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('할 일을 체크하면 완료 수가 바뀌고 줄이 그어진 채 남아요', (tester) async {
    await pumpHome(tester, DateTime(2026, 11, 28, 12));

    await tester.tap(find.text('판례 요약 30개'));
    await tester.pump();

    expect(find.text('4/7'), findsOneWidget);
    expect(find.text('판례 요약 30개'), findsOneWidget);
  });

  testWidgets('건강 타일을 누르면 건강 탭으로 가요', (tester) async {
    await pumpHome(tester, DateTime(2026, 11, 28, 12));

    await tester.tap(find.text('예시 데이터'));
    await tester.pump();

    expect(find.textContaining('Health Connect'), findsOneWidget);
  });

  testWidgets('작은 화면(360폭)에서도 넘침 없이 그려요', (tester) async {
    tester.view.physicalSize = const Size(360, 740) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SuheomPlannerApp(now: DateTime(2026, 11, 29, 15)));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('11월 29일 일요일'), findsOneWidget);
  });
}
