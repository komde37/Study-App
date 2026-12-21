import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/domain/focus_window.dart';
import 'package:study_planner/domain/format.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/domain/now_task.dart';

void main() {
  group('bestFocusWindow', () {
    test('합이 가장 큰 연속 2시간', () {
      final m = List.filled(24, 0)
        ..[14] = 300
        ..[15] = 200
        ..[9] = 400;
      expect(bestFocusWindow(m), const FocusWindow(14, 16));
    });

    test('같으면 이른 시간대', () {
      final m = List.filled(24, 0)
        ..[9] = 100
        ..[10] = 100
        ..[20] = 100
        ..[21] = 100;
      expect(bestFocusWindow(m), const FocusWindow(9, 11));
    });

    test('기록이 없으면 null', () => expect(bestFocusWindow(List.filled(24, 0)), isNull));

    test('24개가 아니면 오류', () => expect(() => bestFocusWindow([1, 2]), throwsArgumentError));
  });

  group('pickNowTask', () {
    final day = DateTime(2026, 11, 28);
    DateTime at(int h, [int m = 0]) => DateTime(2026, 11, 28, h, m);
    final job = CalendarEvent(id: 'job', title: '알바', start: at(18), end: at(22));

    test('완료한 할 일은 빼요', () {
      final t = pickNowTask(
        tasks: [
          StudyTask(id: 'a', subjectId: 'x', title: 'A', start: at(14), done: true),
          StudyTask(id: 'b', subjectId: 'x', title: 'B', start: at(15)),
        ],
        events: const [],
        now: at(14),
        focus: null,
        progressBySubject: const {},
      );
      expect(t?.id, 'b');
    });

    test('일정과 겹치는 할 일은 빼요', () {
      final t = pickNowTask(
        tasks: [
          StudyTask(id: 'a', subjectId: 'x', title: 'A', start: at(19)),
          StudyTask(id: 'b', subjectId: 'x', title: 'B', start: at(22, 30)),
        ],
        events: [job],
        now: at(17),
        focus: null,
        progressBySubject: const {},
      );
      expect(t?.id, 'b');
    });

    test('며칠에 걸친 일정(캠프)은 종일 일정처럼 할 일을 막지 않아요', () {
      final camp = CalendarEvent(
        id: 'camp',
        title: '기숙 캠프',
        start: DateTime(2026, 11, 27, 9),
        end: DateTime(2026, 11, 29, 18),
      );
      final t = pickNowTask(
        tasks: [StudyTask(id: 'a', subjectId: 'x', title: 'A', start: at(15))],
        events: [camp],
        now: at(14),
        focus: null,
        progressBySubject: const {},
      );
      expect(t?.id, 'a');
    });

    test('집중 시간대에는 가장 뒤처진 과목 먼저', () {
      final t = pickNowTask(
        tasks: [
          StudyTask(id: 'eng', subjectId: 'eng', title: '영어', start: at(14)),
          StudyTask(id: 'law', subjectId: 'law', title: '행정법', start: at(15)),
        ],
        events: const [],
        now: at(14, 10),
        focus: const FocusWindow(14, 16),
        progressBySubject: const {'eng': 0.5, 'law': 0.2},
      );
      expect(t?.id, 'law');
    });

    test('집중 시간대가 아니면 가까운 시간 순서', () {
      final t = pickNowTask(
        tasks: [
          StudyTask(id: 'eng', subjectId: 'eng', title: '영어', start: at(14)),
          StudyTask(id: 'law', subjectId: 'law', title: '행정법', start: at(15)),
        ],
        events: const [],
        now: at(13, 50),
        focus: const FocusWindow(9, 11),
        progressBySubject: const {'eng': 0.5, 'law': 0.2},
      );
      expect(t?.id, 'eng');
    });

    // 2026-12-21 팀 확인: 시작 시각이 지났는데 아무것도 안 하면, 다음 일정 시각이 되어도 이전 할 일이 남았어요.
    test('지난 할 일은 다음 할 일 시각이 되면 넘어가요(30분이 안 지났어도)', () {
      final tasks = [StudyTask(id: 'a', title: 'A', start: at(10)), StudyTask(id: 'b', title: 'B', start: at(10, 20))];
      StudyTask? pick(DateTime now) =>
          pickNowTask(tasks: tasks, events: const [], now: now, focus: null, progressBySubject: const {});
      expect(pick(at(10, 19))?.id, 'a');
      expect(pick(at(10, 20))?.id, 'b');
    });

    test('다음 일정(앱 일정 · 캘린더 일정)이 시작돼도 지난 할 일은 넘어가요', () {
      final meeting = CalendarEvent(id: 'm', title: '회의', start: at(10, 15), end: at(11));
      final t = pickNowTask(
        tasks: [
          StudyTask(id: 'a', title: 'A', start: at(10)),
          StudyTask(id: 'b', title: 'B', start: at(11, 30)),
        ],
        events: [meeting],
        now: at(10, 16),
        focus: null,
        progressBySubject: const {},
      );
      expect(t?.id, 'b');
    });

    test('다음 일정이 없으면 시작하고 30분까지 지금 할 일', () {
      final tasks = [StudyTask(id: 'a', title: 'A', start: at(10)), StudyTask(id: 'b', title: 'B', start: at(11))];
      StudyTask? pick(DateTime now) =>
          pickNowTask(tasks: tasks, events: const [], now: now, focus: null, progressBySubject: const {});
      expect(pick(at(10, 29))?.id, 'a');
      expect(pick(at(10, 30))?.id, 'b');
    });

    test('놓친 할 일만 남으면 가장 오래된 것이 아니라 가장 최근에 놓친 것', () {
      final t = pickNowTask(
        tasks: [
          StudyTask(id: 'a', title: 'A', start: at(9)),
          StudyTask(id: 'b', title: 'B', start: at(13)),
        ],
        events: const [],
        now: at(15),
        focus: null,
        progressBySubject: const {},
      );
      expect(t?.id, 'b');
    });

    test('놓친 할 일보다 시간 없이 적은 할 일이 먼저', () {
      final t = pickNowTask(
        tasks: [
          StudyTask(id: 'a', title: 'A', start: at(9)),
          StudyTask(id: 'n', title: 'N', day: day),
        ],
        events: const [],
        now: at(15),
        focus: null,
        progressBySubject: const {},
      );
      expect(t?.id, 'n');
    });

    test('isMissedNow: 다음 일정이 시작됐거나 30분이 지났으면 놓친 할 일', () {
      final a = StudyTask(id: 'a', title: 'A', start: at(10));
      final b = StudyTask(id: 'b', title: 'B', start: at(10, 20));
      final untimed = StudyTask(id: 'n', title: 'N', day: day);
      bool missed(StudyTask t, DateTime now) => isMissedNow(t, tasks: [a, b, untimed], events: const [], now: now);
      expect(missed(a, at(10, 19)), isFalse);
      expect(missed(a, at(10, 20)), isTrue);
      expect(missed(b, at(10, 49)), isFalse);
      expect(missed(b, at(10, 50)), isTrue);
      expect(missed(untimed, at(23)), isFalse);
      expect(missed(a.copyWith(done: true), at(23)), isFalse);
    });

    test('다 했으면 null', () {
      expect(
        pickNowTask(tasks: const [], events: const [], now: day, focus: null, progressBySubject: const {}),
        isNull,
      );
    });
  });

  group('Fmt', () {
    test('날짜', () => expect(Fmt.dateLong(DateTime(2026, 11, 28)), '11월 28일 토요일'));
    test('D-day', () {
      expect(Fmt.dday(DateTime(2026, 11, 28, 23), DateTime(2027, 3, 20)), 'D-112');
      expect(Fmt.dday(DateTime(2027, 3, 20), DateTime(2027, 3, 20)), 'D-day');
    });
    test('일정 시간', () {
      DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);
      expect(Fmt.span(t(28, 18), t(28, 20)), '18–20시');
      expect(Fmt.span(t(28, 18, 30), t(28, 20)), '18:30–20:00');
      expect(Fmt.span(t(28, 22), t(29, 0)), '22–24시', reason: '자정에 끝나면 24시');
      expect(Fmt.span(t(28, 22), t(29, 0), day: DateTime(2026, 11, 28)), '22–24시');
      // 자정을 넘기는 일정은 날마다 그날 몫만.
      expect(Fmt.span(t(28, 23), t(29, 1), day: DateTime(2026, 11, 28)), '23시~');
      expect(Fmt.span(t(28, 23), t(29, 1, 30), day: DateTime(2026, 11, 29)), '~01:30');
      // 금요일 9시부터 일요일 18시까지면 토요일은 종일.
      expect(Fmt.span(t(27, 9), t(29, 18), day: DateTime(2026, 11, 28)), '종일');
      expect(Fmt.span(t(27, 9), t(29, 18), day: DateTime(2026, 11, 29)), '~18시');
      expect(Fmt.span(t(27, 22), t(29, 0), day: DateTime(2026, 11, 28)), '종일');
    });
    test('수면 시간', () => expect(Fmt.hoursMinutes(430), '7:10'));
    test('걸음', () {
      expect(Fmt.steps(6240), '6.2k');
      expect(Fmt.steps(860), '860');
      expect(Fmt.steps(12400), '12k');
    });
    test('운동 시간', () {
      expect(Fmt.duration(35), '35분');
      expect(Fmt.duration(95), '1시간 35분');
    });
  });
}
