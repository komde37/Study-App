import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_planner/app/app.dart';
import 'package:study_planner/app/home_controller.dart';
import 'package:study_planner/data/calendar/calendar_source.dart';
import 'package:study_planner/data/health/health_source.dart';
import 'package:study_planner/data/study/study_repository.dart';
import 'package:study_planner/domain/models.dart';

import '../support/fake_health_source.dart';

/// 다섯 탭에서 누를 수 있는 것(화면 읽기 프로그램이 "버튼"으로 알려 주는 것)을 하나씩 다 눌러 봐요.
/// 누를 때마다 오류나 넘침이 없는지 보고, 열린 창(시트·대화상자·화면)이 있으면 그 안의 것도 한 번씩 눌러 봐요.
///
/// 안드로이드와 iOS 모양, 보통 글씨와 큰 글씨(1.3배)에서 각각 돌려요.
void main() {
  final today = DateTime(2026, 11, 28);
  const tabs = ['홈', '캘린더', '타이머', '건강', '설정'];

  // 테스트 글꼴은 숫자를 정사각형으로 그려서 실제보다 훨씬 넓어요. 앱에 넣은 숫자 글꼴을 실제로 읽어요.
  setUpAll(() async {
    final bytes = File('assets/fonts/SpaceGrotesk-Variable.ttf').readAsBytesSync();
    await (FontLoader('SpaceGrotesk')..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
  });

  /// 빈 상태: 시험 날짜 없음, 과목 하나, 할 일 없음, 건강·캘린더 아직 연결 안 함.
  Future<HomeController> seedEmpty(WidgetTester tester, DateTime Function() clock) async {
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(
      FakeHealthSource(),
      clock: clock,
      db: db,
      calendar: FakeCalendarSource(state: CalendarAccess.notAsked),
    );
    await tester.runAsync(() async {
      await StudyRepository(db).addSubject(name: '영어');
      await c.refresh();
    });
    return c;
  }

  /// 최대치: 과목 이름 20자, 할 일 제목 60자, 과목 8개, 오늘 할 일 12개, 긴 일정 이름.
  Future<HomeController> seedExtreme(WidgetTester tester, DateTime Function() clock) async {
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 900, hrv: 140)),
      clock: clock,
      db: db,
      calendar: FakeCalendarSource(
        events: [
          for (var h = 8; h < 22; h += 3)
            CalendarEvent(
              id: 'ev$h',
              title: '아주 긴 이름의 학원 수업과 스터디 모임 그리고 저녁 약속 $h',
              start: DateTime(2026, 11, 28, h),
              end: DateTime(2026, 11, 28, h + 2),
            ),
        ],
      ),
    );
    await tester.runAsync(() async {
      final repo = StudyRepository(db);
      await repo.setExam('국가직 9급 공무원 일반행정직 필기시험 1차 대비 최종 점검', DateTime(2027, 3, 20));
      final ids = <String>[];
      for (var i = 0; i < 8; i++) {
        final s = await repo.addSubject(name: '행정법총론과각론심화$i과목이름스무자', dailyGoalMinutes: 300);
        ids.add(s.id);
      }
      for (var i = 0; i < 12; i++) {
        await repo.addTask(
          subjectId: ids[i % ids.length],
          title: '기출문제 3회독과 오답노트 정리 그리고 판례 요약 서른 개와 조문 암기 확인하기 $i번째 할 일입니다!!',
          day: today,
          start: i.isEven ? DateTime(2026, 11, 28, 8 + i) : null,
        );
      }
      // 어제 못 한 일(회고에서 다음 날로 · 보류 · 제외를 정해요), 보류함, 제외한 일도 긴 제목으로.
      final yesterday = DateTime(2026, 11, 27);
      for (var i = 0; i < 4; i++) {
        await repo.addTask(
          subjectId: i.isEven ? ids[i] : null,
          title: '어제 못 끝낸 아주 긴 이름의 할 일, 보고서 초안과 회의 자료 정리 그리고 메일 답장까지 한 번에 $i번째!',
          day: yesterday,
          start: i == 0 ? DateTime(2026, 11, 27, 9) : null,
        );
      }
      final late = await repo.tasksBetween(yesterday, yesterday);
      await repo.updateTask(late[2].copyWith(state: TaskState.held));
      await repo.updateTask(late[3].copyWith(state: TaskState.dropped));
      // 지난주에 못 한 일(캘린더 탭 "지난주 돌아보기").
      await repo.addTask(
        title: '지난주에 못 끝낸 아주 긴 이름의 할 일, 세금 신고 서류와 영수증 정리 그리고 은행 방문!',
        day: DateTime(2026, 11, 18),
        start: DateTime(2026, 11, 18, 14),
      );
      await repo.setWeekReview(
        DateTime(2026, 11, 23),
        '수요일 출장으로 운동을 못 함, 다음 주는 아침에 하고 저녁에는 보고서를 마무리하기로 해요. 아주 긴 주간 회고 한 줄!',
      );
      // 습관(이름 30자)과 한 날.
      for (var i = 0; i < 3; i++) {
        final h = await repo.addHabit('아침 일어나서 물 한 잔 마시고 스트레칭 십분 하기 $i', DateTime(2026, 11, 1));
        for (var d = 23; d <= 28; d += 1 + i) {
          await repo.setHabitDone(h, DateTime(2026, 11, d), true);
        }
      }
      // 이번 주 할 일(지난주에서 넘어온 것 포함)과 다음 주 할 일도 긴 제목으로.
      for (final (i, day) in [DateTime(2026, 11, 23), DateTime(2026, 11, 16), DateTime(2026, 11, 30)].indexed) {
        await repo.addTask(
          title: '날을 정하지 않은 아주 긴 이름의 할 일, 은행 서류와 이력서 그리고 여행 짐 챙기기 $i번째!',
          day: day,
          state: TaskState.week,
        );
      }
      for (var d = 27; d >= 1; d--) {
        await repo.startTimer(subjectId: ids[d % ids.length], now: DateTime(2026, 11, 28 - d, 6));
        await repo.stopTimer(DateTime(2026, 11, 28 - d, 23, 50));
      }
      await repo.startTimer(subjectId: ids.first, now: DateTime(2026, 11, 28, 0, 5));
      await c.refresh();
    });
    return c;
  }

  Future<HomeController> seed(WidgetTester tester, DateTime Function() clock) async {
    final db = memoryDb();
    addTearDown(db.close);
    final c = controllerWith(
      FakeHealthSource(state: HealthAccess.granted, samples: lastNight(today, sleepMinutes: 545, hrv: 66)),
      clock: clock,
      db: db,
      calendar: FakeCalendarSource(
        events: [
          CalendarEvent(id: 'job', title: '편의점 알바', start: DateTime(2026, 11, 28, 18), end: DateTime(2026, 11, 28, 22)),
          CalendarEvent(
            id: 'camp',
            title: '기숙 캠프',
            start: DateTime(2026, 11, 29),
            end: DateTime(2026, 11, 30),
            allDay: true,
          ),
        ],
      ),
    );
    await tester.runAsync(() async {
      final repo = StudyRepository(db);
      await repo.setExam('9급 공무원', DateTime(2027, 3, 20));
      final law = await repo.addSubject(name: '행정법', dailyGoalMinutes: 120);
      final eng = await repo.addSubject(name: '영어', dailyGoalMinutes: 60);
      await repo.addSubject(name: '국어', dailyGoalMinutes: 60);
      await repo.addTask(subjectId: law.id, title: '행정법 기출 2회독', day: today, start: DateTime(2026, 11, 28, 16));
      await repo.addTask(subjectId: law.id, title: '판례 요약 30개', day: today, start: DateTime(2026, 11, 28, 17));
      await repo.addTask(subjectId: eng.id, title: '영어 단어 Day 23', day: today);
      await repo.addTask(
        subjectId: eng.id,
        title: '독해 2지문',
        day: DateTime(2026, 11, 30),
        start: DateTime(2026, 11, 30, 9),
      );
      for (var i = 7; i >= 1; i--) {
        await repo.startTimer(subjectId: law.id, now: DateTime(2026, 11, 28 - i, 14));
        await repo.stopTimer(DateTime(2026, 11, 28 - i, 15, 30));
      }
      await repo.startTimer(subjectId: eng.id, now: DateTime(2026, 11, 28, 9));
      await repo.stopTimer(DateTime(2026, 11, 28, 9, 40));
      await c.refresh();
    });
    return c;
  }

  // (OS, 화면 크기, 글씨 배율, 데이터): 흔한 안드로이드, 키가 작은 안드로이드, 요즘 iPhone, iPhone SE,
  // 그리고 빈 상태와 최대치 데이터.
  const variants = [
    (TargetPlatform.android, Size(360, 780), 1.0, '보통'),
    (TargetPlatform.android, Size(360, 640), 1.3, '보통'),
    (TargetPlatform.iOS, Size(393, 852), 1.0, '보통'),
    (TargetPlatform.iOS, Size(375, 667), 1.3, '보통'),
    (TargetPlatform.android, Size(360, 780), 1.0, '빈 상태'),
    (TargetPlatform.iOS, Size(375, 667), 1.3, '최대치'),
    (TargetPlatform.android, Size(360, 640), 1.3, '최대치'),
    // iPad는 돌릴 수 있어요(iPhone은 세로 고정).
    (TargetPlatform.iOS, Size(1024, 768), 1.3, '최대치'),
    // 1세대 iPhone SE(320폭, iOS 15까지 지원): 360폭으로 그려 비율대로 줄여요.
    (TargetPlatform.iOS, Size(320, 568), 1.3, '최대치'),
    // 갤럭시 폴드 바깥 화면(344폭), 막 시작한 타이머(시계가 짧아 줄지 않는 때).
    (TargetPlatform.android, Size(344, 882), 1.3, '보통+타이머'),
    // 휴대폰 설정에서 "애니메이션 삭제"(iOS "동작 줄이기")를 켠 사람: 움직임 시간이 0이 돼요.
    (TargetPlatform.android, Size(360, 640), 1.3, '최대치·동작 줄이기'),
  ];
  for (final (platform, size, scale, data) in variants) {
    {
      testWidgets('누를 수 있는 것을 하나씩 다 눌러도 오류·넘침·잘린 글자가 없어요'
          '(${platform.name} ${size.width.toInt()}×${size.height.toInt()}, 글씨 $scale배, $data)', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final handle = tester.ensureSemantics();
        if (data.contains('동작 줄이기')) {
          tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
            disableAnimations: true,
          );
          addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
        }

        var now = DateTime(2026, 11, 28, 14, 10);
        final c = await switch (data) {
          '빈 상태' => seedEmpty(tester, () => now),
          '최대치' || '최대치·동작 줄이기' => seedExtreme(tester, () => now),
          _ => seed(tester, () => now),
        };
        if (data.contains('타이머')) {
          await tester.runAsync(() => c.startTimer(subjectId: c.data.subjects.first.id));
        }
        await tester.pumpWidget(StudyPlannerApp(controller: c));
        await tester.pumpAndSettle();

        final problems = <String>[];
        var pressed = 0;

        Future<void> settle() async {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
          await tester.pumpAndSettle();
        }

        NavigatorState nav() => tester.state<NavigatorState>(find.byType(Navigator).first);

        Future<void> closeRoutes() async {
          for (var i = 0; i < 4 && nav().canPop(); i++) {
            nav().pop();
            await settle();
          }
        }

        Future<void> goTo(String tab) async {
          await closeRoutes();
          tester.semantics.tap(
            find.semantics.byPredicate((n) => n.label == tab && n.getSemanticsData().hasAction(SemanticsAction.tap)),
          );
          await settle();
        }

        /// 칸 높이에 눌려 줄 중간이 잘린 글. 말줄임하는 글(maxLines)은 그 줄 수까지의 높이와 비교해요.
        void checkClipped(String where) {
          // 플러터 기본 날짜·시간 고르기 창은 테스트 글꼴(글자마다 정사각형)에서만 숫자가 칸을 넘어요. 빼고 봐요.
          if (find.byType(DatePickerDialog).evaluate().isNotEmpty ||
              find.byType(TimePickerDialog).evaluate().isNotEmpty) {
            return;
          }
          for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
            if (!p.hasSize || !p.attached) continue;
            if (p.size.height + 0.5 < p.getMaxIntrinsicHeight(p.size.width)) {
              problems.add('$where › 글자가 잘려요: "${p.text.toPlainText()}"');
            }
          }
        }

        /// "버튼"이라고 알려 주면서 화면 읽기 프로그램으로 누를 수 없는 것.
        void checkButtonsTappable(String where) {
          for (final node in find.semantics.byFlag(SemanticsFlag.isButton).evaluate()) {
            final data = node.getSemanticsData();
            if (data.flagsCollection.isEnabled == Tristate.isFalse) continue;
            if (!data.hasAction(SemanticsAction.tap)) {
              problems.add('$where › "${node.label}" 버튼인데 화면 읽기로 누를 수 없어요');
            }
          }
        }

        /// 지금 화면에서 누를 수 있는 것: (동작, 이름, 같은 이름 중 몇 번째).
        List<(SemanticsAction, String, int)> targets({bool skipTabs = true}) {
          final seen = <String, int>{};
          final out = <(SemanticsAction, String, int)>[];
          for (final action in [SemanticsAction.tap, SemanticsAction.longPress]) {
            for (final node in find.semantics.byAction(action).evaluate()) {
              final label = node.label;
              if (skipTabs && tabs.contains(label)) continue;
              final key = '${action.name}|$label';
              final i = seen[key] = (seen[key] ?? -1) + 1;
              out.add((action, label, i));
            }
          }
          return out;
        }

        Future<bool> press((SemanticsAction, String, int) t, String where) async {
          final (action, label, i) = t;
          final matches = find.semantics.byPredicate(
            (n) => n.label == label && n.getSemanticsData().hasAction(action) && !(tabs.contains(label)),
          );
          if (matches.evaluate().length <= i) return false;
          try {
            tester.semantics.performAction(matches.at(i), action);
            pressed++;
            await settle();
          } catch (e) {
            problems.add('$where › "$label"(${action.name}) 누를 때: $e');
          }
          final err = tester.takeException();
          if (err != null) problems.add('$where › "$label"(${action.name}) 뒤: $err');
          checkClipped('$where › "$label"(${action.name}) 뒤');
          return true;
        }

        for (final tab in tabs) {
          await goTo(tab);
          checkButtonsTappable(tab);
          for (final t in targets()) {
            await goTo(tab);
            final routesBefore = nav().canPop();
            if (!await press(t, tab)) continue;
            // 새 창이 열렸으면 그 안의 것도 하나씩 눌러 봐요(창은 매번 다시 열어요).
            if (!routesBefore && nav().canPop()) {
              checkButtonsTappable('$tab › "${t.$2}"');
              final inner = targets(skipTabs: false);
              for (final u in inner) {
                await goTo(tab);
                if (!await press(t, tab)) break;
                if (!nav().canPop()) break;
                await press(u, '$tab › "${t.$2}"');
              }
            }
          }
          // 시간이 흘러도(타이머가 돌아도) 괜찮은지 1분 넘겨 봐요.
          now = now.add(const Duration(minutes: 1));
          await tester.pump(const Duration(minutes: 1));
          await settle();
          final err = tester.takeException();
          if (err != null) problems.add('$tab › 1분 뒤: $err');
        }

        await closeRoutes();
        handle.dispose();
        debugDefaultTargetPlatformOverride = null;
        expect(pressed, greaterThan(data == '빈 상태' ? 20 : 40), reason: '충분히 많이 눌러 봤는지');
        expect(problems.toSet().toList(), isEmpty, reason: problems.toSet().join('\n'));
      });
    }
  }
}
