import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';

/// 실제 폰 크기에서 화면이 넘치지 않는지(오버플로가 나면 테스트가 실패해요)와
/// 주요 동작을 확인해요.
void main() {
  Future<void> pumpAt(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const StudyPlannerApp());
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(390, 844), Size(360, 780), Size(412, 915)]) {
    testWidgets('${size.width.toInt()}폭에서 홈 타일이 넘치지 않아요', (tester) async {
      await pumpAt(tester, size);
      expect(tester.takeException(), isNull);
      expect(find.text('11월 28일 토요일'), findsOneWidget);
      expect(find.text('D-112'), findsOneWidget);
    });
  }

  testWidgets('시안과 같은 값이 보여요', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(find.text('컨디션'), findsOneWidget);
    expect(find.text('지금'), findsOneWidget);
    expect(find.text('기출 2회독'), findsOneWidget);
    expect(find.text('오늘 일정'), findsOneWidget);
    expect(find.text('14–16시'), findsOneWidget);
    expect(find.text('7:10'), findsOneWidget);
    for (final name in ['행정법', '영어', '국어', '한국사']) {
      expect(find.text(name), findsWidgets);
    }
  });

  testWidgets('과목 타일을 누르면 오늘 일정이 그 과목 할 일로 바뀌어요', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(find.text('편의점 알바 18–22시'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp('^영어 오늘')));
    await tester.pumpAndSettle();
    expect(find.text('영어 할 일'), findsOneWidget);
    expect(find.text('영어 단어 Day 23'), findsOneWidget);
    expect(find.text('편의점 알바 18–22시'), findsNothing);

    // 다시 누르면 전체로 돌아가요.
    await tester.tap(find.bySemanticsLabel(RegExp('^영어 오늘')));
    await tester.pumpAndSettle();
    expect(find.text('오늘 일정'), findsOneWidget);
  });

  testWidgets('할 일을 체크하면 완료 수가 올라가요', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(find.text('3/7'), findsOneWidget);
    await tester.tap(find.text('판례 요약 30개'));
    await tester.pumpAndSettle();
    expect(find.text('4/7'), findsOneWidget);
  });
}
