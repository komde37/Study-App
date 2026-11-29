import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:suheom_planner/app/app.dart';
import 'package:suheom_planner/data/app_database.dart';
import 'package:suheom_planner/data/health_gateway.dart';
import 'package:suheom_planner/design/motion.dart';
import 'package:suheom_planner/features/goal/goal_screen.dart';
import 'package:suheom_planner/design/tokens.dart';
import 'package:suheom_planner/domain/health_summary.dart';

import 'fake_health_gateway.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() {
    AppText.useGoogleFonts = false;
    // 계속 도는 장식 애니메이션(링 위 숫자)은 끄고 테스트해요.
    Ambient.enabled = false;
  });

  Future<void> pumpApp(
    WidgetTester tester,
    DateTime now, {
    Size size = const Size(390, 844),
    FakeHealthGateway? health,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    await tester.pumpWidget(SuheomPlannerApp(database: db, now: now, healthGateway: health ?? FakeHealthGateway()));
    // DB에서 읽어 오는 첫 로드가 끝날 때까지.
    for (var i = 0; i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    // 첫 화면 애니메이션(타일 떠오르기, 링 차오르기, 숫자 올라가기)이 끝날 때까지.
    await tester.pumpAndSettle();
  }

  Future<void> settleDb(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await tester.pumpAndSettle();
  }

  testWidgets('홈 화면이 시안의 타일을 그려요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    expect(find.text('11월 28일 토요일'), findsOneWidget);
    expect(find.text('D-112'), findsOneWidget);
    expect(find.text('82'), findsOneWidget);
    expect(find.text('평소보다 좋아요'), findsOneWidget);
    expect(find.text('행정법 기출 2회독'), findsWidgets);
    expect(find.text('14:00'), findsOneWidget);
    expect(find.text('14–16시'), findsOneWidget);
    expect(find.text('3/7'), findsOneWidget);
    expect(find.text('알바 18–22시'), findsOneWidget);
    expect(find.text('7:10'), findsOneWidget);
    expect(find.text('6.2k'), findsOneWidget);
    expect(find.text('예시 데이터'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('할 일을 체크하면 기기에 저장되고 줄이 그어진 채 남아요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    await tester.tap(find.text('판례 요약 30개'));
    await settleDb(tester);

    expect(find.text('4/7'), findsOneWidget);
    expect(find.text('판례 요약 30개'), findsOneWidget);
  });

  testWidgets('+로 할 일을 추가해요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    await tester.tap(find.byTooltip('할 일 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '모의고사 1회');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '추가'));
    await settleDb(tester);
    await tester.pumpAndSettle();

    expect(find.text('3/8'), findsOneWidget);
    expect(find.text('모의고사 1회'), findsOneWidget);
  });

  testWidgets('할 일을 길게 누르면 지울 수 있어요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    await tester.longPress(find.text('판례 요약 30개'));
    await tester.pumpAndSettle();
    // iOS 액션 시트의 "삭제"
    expect(find.text('취소'), findsOneWidget);
    await tester.tap(find.text('삭제'));
    await settleDb(tester);
    await tester.pumpAndSettle();

    expect(find.text('판례 요약 30개'), findsNothing);
    expect(find.text('3/6'), findsOneWidget);
  });

  testWidgets('지금 할 일을 누르면 그 과목으로 타이머가 열려요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    await tester.tap(find.text('14:00'));
    await tester.pumpAndSettle();

    expect(find.text('집중 타이머'), findsOneWidget);
    expect(find.textContaining('행정법 0분 / 2시간'), findsOneWidget);

    await tester.tap(find.text('시작'));
    await tester.pump();
    // "끝내기" 버튼이 옆에서 펼쳐질 시간.
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('일시정지'), findsOneWidget);
    expect(find.text('집중 중'), findsOneWidget);
    await tester.tap(find.text('끝내기'));
    await settleDb(tester);
    await tester.pump();
    expect(find.text('1분보다 짧아서 저장하지 않았어요'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('목표 탭에서 예시 데이터를 지우면 홈이 비어요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    await tester.tap(find.byTooltip('목표'));
    await tester.pumpAndSettle();
    expect(find.text('2027년 3월 20일'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('예시 데이터 지우기'),
      200,
      // 가로 페이지와 다른 탭 목록도 스크롤 영역이라, 목표 화면의 세로 목록을 집어서 스크롤해요.
      scrollable: find.descendant(of: find.byType(GoalScreen), matching: find.byType(Scrollable)).first,
    );
    await tester.tap(find.text('예시 데이터 지우기'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '지우기'));
    await settleDb(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('홈'));
    await tester.pumpAndSettle();
    expect(find.text('0/0'), findsOneWidget);
    expect(find.text('기록 없음'), findsOneWidget);
  });

  testWidgets('건강 타일을 누르면 건강 탭으로 가요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    await tester.tap(find.text('예시 데이터'));
    await tester.pumpAndSettle();

    expect(find.text('이 기기에서는 연결할 수 없어요'), findsOneWidget);
  });

  testWidgets('건강앱을 연결하면 홈이 실제 값으로 바뀌어요', (tester) async {
    final now = DateTime(2026, 11, 28, 12);
    final records = <HealthRecord>[
      // 지난 10일: 매일 밤 6시간 수면, 오전 걸음 5000
      for (var k = 1; k <= 10; k++) ...[
        HealthRecord(HealthKind.sleep, DateTime(2026, 11, 28 - k, 1), DateTime(2026, 11, 28 - k, 7)),
        HealthRecord(HealthKind.steps, DateTime(2026, 11, 28 - k, 9), DateTime(2026, 11, 28 - k, 10), 5000),
      ],
      // 어젯밤 8시간, 오늘 걸음 2000
      HealthRecord(HealthKind.sleep, DateTime(2026, 11, 27, 23), DateTime(2026, 11, 28, 7)),
      HealthRecord(HealthKind.steps, DateTime(2026, 11, 28, 9), DateTime(2026, 11, 28, 10), 2000),
    ];
    final gateway = FakeHealthGateway(status: HealthAccess.notConnected, records: records);
    await pumpApp(tester, now, health: gateway);

    await tester.tap(find.byTooltip('건강'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('건강앱 연결'));
    await settleDb(tester);
    await tester.pump();
    expect(gateway.connectCalls, 1);
    expect(find.text('연결됐어요'), findsOneWidget);

    await tester.tap(find.byTooltip('홈'));
    await tester.pumpAndSettle();
    expect(find.text('8:00'), findsOneWidget);
    expect(find.text('2.0k'), findsOneWidget);
    expect(find.text('12:00 동기화'), findsOneWidget);
  });

  testWidgets('유리 탭바를 오른쪽으로 끌면 캡슐이 따라가 다음 탭으로 바뀌어요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    // 홈 아이콘 위에서 시작해 오른쪽으로 두 칸쯤 끌기.
    final home = tester.getCenter(find.byTooltip('홈'));
    final timer = tester.getCenter(find.byTooltip('타이머'));
    await tester.dragFrom(home, Offset(timer.dx - home.dx, 0));
    await tester.pumpAndSettle();

    expect(find.text('집중 타이머'), findsOneWidget);
  });

  testWidgets('스크롤하면 큰 제목이 위쪽 유리 막대의 작은 제목으로 접혀요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));
    await tester.tap(find.byTooltip('목표'));
    await tester.pumpAndSettle();
    expect(find.text('목표'), findsOneWidget);

    await tester.drag(find.text('하루 목표'), const Offset(0, -120));
    await tester.pumpAndSettle();

    // 본문의 큰 제목 + 위쪽 막대의 작은 제목.
    expect(find.text('목표'), findsNWidgets(2));
  });

  testWidgets('시트가 올라오면 뒤 화면이 살짝 작아졌다가 닫으면 돌아와요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    double shellScale() {
      final t = tester.widget<Transform>(
        find.descendant(of: find.byType(SheetDepthEffect), matching: find.byType(Transform)).first,
      );
      return t.transform.entry(0, 0); // x축 배율
    }

    expect(shellScale(), closeTo(1, 1e-6));
    await tester.tap(find.byTooltip('할 일 추가'));
    await tester.pumpAndSettle();
    expect(shellScale(), lessThan(0.95));

    await tester.tapAt(const Offset(200, 40)); // 시트 바깥(어두운 부분)
    await tester.pumpAndSettle();
    expect(shellScale(), closeTo(1, 1e-6));
  });

  testWidgets('지금 할 일의 링을 누르면 세 버튼으로 펼쳐지고, 완료하면 다음 할 일로 넘어가요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));
    expect(find.text('완료'), findsNothing);

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    expect(find.text('시작'), findsOneWidget);
    expect(find.text('완료'), findsOneWidget);
    expect(find.text('미루기'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.check_rounded));
    await settleDb(tester);

    expect(find.text('4/7'), findsOneWidget);
    expect(find.text('16:00'), findsOneWidget); // 다음 할 일(판례 요약)의 시작 시각
    expect(find.text('완료'), findsNothing); // 다시 링 하나로 접혀요
  });

  testWidgets('미루기를 누르면 지금 할 일이 30분 뒤로 밀려요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.update_rounded));
    await settleDb(tester);

    expect(find.text('14:30'), findsOneWidget);
  });

  testWidgets('화면을 왼쪽으로 밀면 다음 탭으로 넘어가요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();

    expect(find.text('다음 단계에서 만들어요.'), findsOneWidget); // 캘린더 탭
  });

  testWidgets('작은 화면(360폭)에서도 넘침 없이 그려요', (tester) async {
    await pumpApp(tester, DateTime(2026, 11, 29, 15), size: const Size(360, 740));

    expect(tester.takeException(), isNull);
    expect(find.text('11월 29일 일요일'), findsOneWidget);

    // 좁은 타일에서도 세 버튼으로 펼쳐질 자리가 있어요.
    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pumpAndSettle();
    expect(find.text('미루기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"동작 줄이기"를 켜도 모든 기능이 그대로 동작해요', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpApp(tester, DateTime(2026, 11, 28, 12));

    await tester.tap(find.byIcon(Icons.more_horiz_rounded));
    await tester.pump();
    expect(find.text('완료'), findsOneWidget);

    await tester.tap(find.byTooltip('목표'));
    await tester.pump();
    expect(find.text('2027년 3월 20일'), findsOneWidget);

    await tester.tap(find.byTooltip('홈'));
    await tester.pump();
    await tester.tap(find.byTooltip('할 일 추가'));
    await tester.pumpAndSettle();
    expect(find.text('할 일 추가'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
