import 'package:flutter/services.dart' show SystemChrome;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';

import '../support/fake_health_source.dart';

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
    // 지금 할 일 카드와 시간순 오늘 일정. 시안도 수험이 아니라 범용 일정(업무 · 개인 · 운동 · 공부)이에요.
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, 업무, 분기 보고서 초안, 14:00 시작')), findsOneWidget);
    expect(find.text('택배 반품 접수'), findsOneWidget);
    expect(find.text('오늘 일정'), findsOneWidget);
    expect(find.bySemanticsLabel('캘린더 일정 저녁 약속, 18:00부터 21:00까지'), findsOneWidget);
    expect(find.textContaining('시험'), findsNothing);
    // 수면 막대는 채움 위·아래로 글씨를 두 벌 그려서, 화면 읽기 문구로 하나인지 봐요.
    expect(find.bySemanticsLabel(RegExp('^수면 7:10')), findsOneWidget);
    // 확정 시안의 건강 모듈: 세로 막대 둘, 원 둘, 알약 하나.
    for (final label in ['수면 7:10', '어제 운동', '걸음', '회복']) {
      expect(find.bySemanticsLabel(RegExp('^$label')), findsOneWidget, reason: label);
    }
    expect(find.text('건강 앱'), findsOneWidget);
    // 막대마다 "평소" 선이 있어요(채움 위·아래 두 벌로 그려서 글자 위젯은 막대마다 둘).
    expect(find.text('평소'), findsNWidgets(4));
  });

  testWidgets('일정 제목을 누르면 분류를 골라 그 분류의 할 일만 봐요', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(find.text('저녁 약속'), findsOneWidget);

    await tester.tap(find.text('오늘 일정'));
    await tester.pumpAndSettle();
    expect(find.text('분류별로 보기'), findsOneWidget);
    for (final name in ['전체 일정', '업무', '개인', '운동', '공부']) {
      expect(find.text(name), findsWidgets, reason: name);
    }
    await tester.tap(find.text('개인').last);
    await tester.pumpAndSettle();
    expect(find.text('개인 할 일'), findsOneWidget);
    expect(find.text('은행 서류 제출'), findsOneWidget);
    expect(find.text('택배 반품 접수'), findsNothing);
    expect(find.text('저녁 약속'), findsNothing);

    // 전체 일정을 고르면 돌아가요.
    await tester.tap(find.text('개인 할 일'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('전체 일정'));
    await tester.pumpAndSettle();
    expect(find.text('오늘 일정'), findsOneWidget);
    expect(find.text('저녁 약속'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('건강 앱을 연결하면 컨디션과 건강 타일에 내 값이 들어가요', (tester) async {
    final source = FakeHealthSource(samples: steadyLife(lastDay: DateTime(2026, 11, 28)));
    final controller = controllerWith(source, clock: () => DateTime(2026, 11, 28, 14, 10));
    await controller.study.addSubject(name: '행정법');
    await controller.refresh();
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(StudyPlannerApp(controller: controller));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('건강 앱 연결'), findsOneWidget);
    expect(find.text('7:10'), findsNothing);

    // 건강 기록은 민감정보라 권한을 묻기 전에 동의 창이 먼저 떠요.
    await tester.tap(find.bySemanticsLabel('컨디션, 건강 앱 연결'));
    await tester.pumpAndSettle();
    expect(find.text('건강 기록 읽기 동의'), findsOneWidget);
    expect(source.requestCount, 0);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('동의하고 연결하기'));
    await tester.tap(find.text('동의하고 연결하기'));
    await tester.pumpAndSettle();
    expect(source.requestCount, 1);
    expect(controller.healthConsent, isTrue);
    expect(find.text('건강 앱 연결'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('^수면 7:10')), findsOneWidget);
    expect(find.text('평소와 비슷해요'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 2026-12-21 팀 확인: 시작 시각이 지났는데 아무것도 안 하면, 다음 일정 시각이 되어도 이전 할 일이 남았어요.
  testWidgets('지난 할 일은 다음 할 일 시각이 되면 지금 카드에서 넘어가고, 밀린 할 일로 가요', (tester) async {
    var now = DateTime(2026, 11, 28, 10, 19);
    final controller = controllerWith(FakeHealthSource(), clock: () => now);
    final day = DateTime(2026, 11, 28);
    await controller.study.addTask(title: '보고서 쓰기', day: day, start: DateTime(2026, 11, 28, 10));
    await controller.study.addTask(title: '메일 답장', day: day, start: DateTime(2026, 11, 28, 10, 20));
    await controller.refresh();
    tester.view.physicalSize = const Size(360, 780) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(StudyPlannerApp(controller: controller));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, 보고서 쓰기, 10:00 시작')), findsOneWidget);
    expect(find.textContaining('밀린 할 일'), findsNothing);

    now = DateTime(2026, 11, 28, 10, 20);
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^지금 할 일, 메일 답장, 10:20 시작')), findsOneWidget);
    expect(find.text('밀린 할 일 1개 · 빈 시간에 다시 놓기'), findsOneWidget);

    // 남은 게 놓친 할 일뿐이면 가장 최근에 놓친 것을 "지남"으로 보여요.
    now = DateTime(2026, 11, 28, 11);
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^지난 할 일, 메일 답장, 10:20 시작이었어요')), findsOneWidget);
    expect(find.text('지남'), findsOneWidget);
    expect(find.text('밀린 할 일 2개 · 빈 시간에 다시 놓기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('흰 바탕이라 상태 표시줄과 탐색 막대 아이콘을 검게 그려요', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
    expect(SystemChrome.latestStyle?.systemNavigationBarIconBrightness, Brightness.dark);
  });

  testWidgets('할 일을 체크하면 완료 수가 올라가요', (tester) async {
    await pumpAt(tester, const Size(390, 844));
    expect(find.text('3/7'), findsOneWidget);
    // 줄 오른쪽 동그라미가 체크예요(줄을 누르면 고치기).
    await tester.tap(find.bySemanticsLabel('회의 자료 정리 완료'));
    await tester.pumpAndSettle();
    expect(find.text('4/7'), findsOneWidget);
  });
}
