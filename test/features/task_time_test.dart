import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/design/widgets/sheet.dart';
import 'package:study_planner/design/widgets/time_wheel.dart';
import 'package:study_planner/features/edit/task_sheet.dart';
import 'package:study_planner/domain/models.dart';

/// 할 일 시간 고르기: 다이얼 대신 빠른 칩과 시·분 바퀴.
/// 저장 버튼까지 내려서 눌러요.
Future<void> save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('저장'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('저장'));
}

void main() {
  group('빠른 칩', () {
    test('오늘이면 지금부터 5분 단위로 올린 시각', () {
      final q = quickTimes(day: DateTime(2026, 11, 30), now: DateTime(2026, 11, 30, 9, 33));
      expect(q, [
        ('지금', const TimeOfDay(hour: 9, minute: 35)),
        ('+30분', const TimeOfDay(hour: 10, minute: 5)),
        ('+1시간', const TimeOfDay(hour: 10, minute: 35)),
      ]);
    });

    test('자정을 넘는 칩은 빼고, 다 넘어도 "지금"은 남겨요', () {
      expect(quickTimes(now: DateTime(2026, 11, 30, 23, 50)), [('지금', const TimeOfDay(hour: 23, minute: 50))]);
      expect(quickTimes(now: DateTime(2026, 11, 30, 23, 58)), [('지금', const TimeOfDay(hour: 23, minute: 58))]);
    });

    test('다른 날이면 아침·오후·저녁', () {
      final q = quickTimes(day: DateTime(2026, 12, 1), now: DateTime(2026, 11, 30, 9, 33));
      expect([for (final c in q) c.$1], ['9시', '14시', '19시']);
    });
  });

  const subjects = [Subject(id: 'kor', name: '국어', paletteIndex: 0, dailyGoalMinutes: 60)];

  /// 창을 열고, 닫힐 때 결과를 주는 Future를 돌려줘요(async 함수가 Future를 그대로 돌려주면 닫힐 때까지 기다려서 상자에 담아요).
  Future<({Future<SheetResult<TaskDraft>?> result})> Function() open(WidgetTester tester, {StudyTask? initial}) {
    late Future<SheetResult<TaskDraft>?> result;
    return () async {
      tester.view.physicalSize = const Size(390, 844) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => result = showTaskSheet(
                  context,
                  subjects: subjects,
                  initial: initial,
                  day: DateTime(2026, 11, 30),
                  now: DateTime(2026, 11, 30, 9, 33),
                ),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      return (result: result);
    };
  }

  testWidgets('저장 버튼이 화면 안에 있어요(키보드가 내려간 뒤)', (tester) async {
    await open(tester)();
    await tester.enterText(find.byType(TextField), '강기분');
    await tester.tap(find.text('지금'));
    await tester.pumpAndSettle();
    final button = tester.getRect(find.text('저장'));
    expect(button.bottom, lessThan(844));
  });

  testWidgets('칩을 누르면 키보드가 내려가고 바퀴가 열려요. 바퀴를 굴린 시각으로 저장해요', (tester) async {
    final result = (await open(tester)()).result;
    expect(find.byType(TimeWheel), findsNothing);
    await tester.enterText(find.byType(TextField), '강기분');
    await tester.tap(find.text('+30분'));
    await tester.pumpAndSettle();
    expect(find.byType(TimeWheel), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);

    // 시 바퀴를 한 칸 위로(10시 → 11시).
    await tester.drag(find.text('10').first, const Offset(0, -40));
    await tester.pumpAndSettle();
    expect(find.text('+30분'), findsOneWidget);

    await save(tester);
    await tester.pumpAndSettle();
    final saved = (await result)! as Saved<TaskDraft>;
    expect(saved.value.time, const TimeOfDay(hour: 11, minute: 5));
  });

  testWidgets('칩을 바꾸면 바퀴가 그 시각으로 굴러가요', (tester) async {
    final result = (await open(tester)()).result;
    await tester.enterText(find.byType(TextField), '시발점');
    await tester.tap(find.text('지금'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+1시간'));
    await tester.pumpAndSettle();
    await save(tester);
    await tester.pumpAndSettle();
    expect(((await result)! as Saved<TaskDraft>).value.time, const TimeOfDay(hour: 10, minute: 35));
  });

  testWidgets('5분 단위가 아닌 시각(9:44)도 그대로 두고, 없음을 누르면 시간을 지워요', (tester) async {
    final task = StudyTask(id: 't', subjectId: 'kor', title: '강기분', start: DateTime(2026, 11, 30, 9, 44));
    var result = (await open(tester, initial: task)()).result;
    expect(find.text('44'), findsOneWidget);
    await save(tester);
    await tester.pumpAndSettle();
    expect(((await result)! as Saved<TaskDraft>).value.time, const TimeOfDay(hour: 9, minute: 44));

    result = (await open(tester, initial: task)()).result;
    await tester.tap(find.text('없음'));
    await tester.pumpAndSettle();
    expect(find.byType(TimeWheel), findsNothing);
    await save(tester);
    await tester.pumpAndSettle();
    expect(((await result)! as Saved<TaskDraft>).value.time, isNull);
  });
}
