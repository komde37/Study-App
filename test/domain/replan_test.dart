import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/domain/replan.dart';

/// 계획이 틀어졌을 때 다시 놓기: 고정 약속(캘린더 일정)은 그대로, 할 일만 빈 시간으로.
void main() {
  // 2026-12-02 수요일, 12-03 목요일.
  DateTime wed(int h, [int m = 0]) => DateTime(2026, 12, 2, h, m);
  DateTime thu(int h, [int m = 0]) => DateTime(2026, 12, 3, h, m);
  StudyTask task(String id, DateTime? start, {DateTime? day, bool done = false}) =>
      StudyTask(id: id, subjectId: 'law', title: id, day: day ?? start, start: start, done: done);
  CalendarEvent event(String id, DateTime start, DateTime end, {bool allDay = false}) =>
      CalendarEvent(id: id, title: id, start: start, end: end, allDay: allDay);

  group('빈 시간', () {
    test('원하는 시각이 비어 있으면 그대로', () {
      expect(freeSlot(day: thu(0), busy: const [], prefer: thu(16)), thu(16));
    });

    test('막혀 있으면 가장 가까운 빈 시간(같은 거리면 이른 쪽)', () {
      // 목 15~18시 학원. 16시를 원하면 14시(2시간 전)와 18시(2시간 뒤)가 같은 거리라 이른 14시.
      final busy = [Busy(thu(15), thu(18))];
      expect(freeSlot(day: thu(0), busy: busy, prefer: thu(16)), thu(14));
      // 17시를 원하면 18시가 더 가까워요.
      expect(freeSlot(day: thu(0), busy: busy, prefer: thu(17)), thu(18));
    });

    test('1시간 길이가 들어가야 해요(일정 사이 30분 틈은 건너뛰어요)', () {
      final busy = [Busy(thu(8), thu(10)), Busy(thu(10, 30), thu(12))];
      expect(freeSlot(day: thu(0), busy: busy), thu(12));
    });

    test('하루 범위(8~23시) 밖은 고르지 않고, 다 막히면 null', () {
      expect(freeSlot(day: thu(0), busy: const [], prefer: thu(6)), thu(8));
      expect(freeSlot(day: thu(0), busy: const [], prefer: thu(23)), thu(22));
      expect(freeSlot(day: thu(0), busy: [Busy(thu(7), thu(23))]), isNull);
    });

    test('지금 이후만: 30분 단위로 올려서 찾아요', () {
      expect(roundUpTo(wed(14, 10), slotStep), wed(14, 30));
      expect(roundUpTo(wed(14, 30), slotStep), wed(14, 30));
      expect(roundUpTo(DateTime(2026, 12, 2, 14, 30, 1), slotStep), wed(15));
      expect(freeSlot(day: wed(0), busy: const [], notBefore: wed(14, 10)), wed(14, 30));
    });

    test('막힌 시간: 종일·며칠짜리 일정과 끝낸 할 일, 다른 날은 빼요', () {
      final busy = busyOn(
        thu(0),
        events: [
          event('lesson', thu(15), thu(18)),
          event('holiday', thu(0), DateTime(2026, 12, 4), allDay: true),
          event('camp', wed(9), DateTime(2026, 12, 5, 18)),
          event('night', wed(23), thu(1)),
        ],
        tasks: [
          task('a', thu(9)),
          task('b', thu(11), done: true),
          task('c', wed(9)),
          task('d', null, day: thu(0)),
        ],
        except: {'x'},
      );
      expect([for (final b in busy) (b.start, b.end)], [(thu(15), thu(18)), (wed(23), thu(1)), (thu(9), thu(10))]);
    });
  });

  group('연기: 다음 날 고정 약속을 피한 빈 시간', () {
    test('다음 날 같은 시각이 비어 있으면 그 시각, 처음 날짜를 기억해요', () {
      final t = task('기출', wed(16));
      final move = postponeToNextDay(t, now: wed(16, 5), events: const [], tasks: [t]);
      expect(move.day, thu(0));
      expect(move.start, thu(16));
      expect(move.changesDay, isTrue);
      expect(move.moved.movedFrom, wed(0));
      expect(move.moved.onDay, thu(0));
    });

    test('다음 날 그 시각에 약속이 있으면 피하고, 다른 할 일도 피해요', () {
      final t = task('기출', wed(16));
      final other = task('판례', thu(14));
      final move = postponeToNextDay(t, now: wed(16, 5), events: [event('학원', thu(15), thu(18))], tasks: [t, other]);
      // 16시 근처: 14~15시는 판례, 15~18시는 학원 → 13시(3시간 전)와 18시(2시간 뒤) 중 18시.
      expect(move.start, thu(18));
    });

    test('두 번 미뤄도 처음 날짜는 그대로예요(수 → 금)', () {
      final t = task('기출', wed(16));
      final once = postponeToNextDay(t, now: wed(16, 5), events: const [], tasks: [t]).moved;
      final twice = postponeToNextDay(once, now: thu(16, 5), events: const [], tasks: [once]).moved;
      expect(twice.onDay, DateTime(2026, 12, 4));
      expect(twice.movedFrom, wed(0));
    });

    test('시각이 없던 할 일은 시간 없이, 지난 날 할 일은 내일로', () {
      final untimed = task('단어', null, day: wed(0));
      final m1 = postponeToNextDay(untimed, now: wed(20), events: const [], tasks: [untimed]);
      expect((m1.day, m1.start), (thu(0), null));

      final old = task('오답', DateTime(2026, 11, 30, 9));
      final m2 = postponeToNextDay(old, now: wed(20), events: const [], tasks: [old]);
      expect((m2.day, m2.start), (thu(0), thu(9)));
    });

    test('다음 날이 꽉 차 있으면 시간 없이 다음 날로', () {
      final t = task('기출', wed(16));
      final move = postponeToNextDay(t, now: wed(16, 5), events: [event('종일 근무', thu(7), thu(23, 30))], tasks: [t]);
      expect((move.day, move.start), (thu(0), null));
    });

    test('일정에 붙은 할 일은 날을 옮기면 연결이 끊어져요', () {
      final linked = StudyTask(
        id: 'r',
        subjectId: 'law',
        title: '수업 복습',
        start: wed(18),
        link: EventLink(eventId: 'lesson', eventStart: wed(15), eventTitle: '학원'),
      );
      final moved = postponeToNextDay(linked, now: wed(19), events: const [], tasks: [linked]).moved;
      expect(moved.link, isNull);
    });
  });

  group('남은 일 다시 배치', () {
    test('밀린 할 일만(30분 넘게 지난 것), 시작 순서로 지금 이후 빈 시간에', () {
      final tasks = [
        task('a', wed(9)),
        task('b', wed(11)),
        task('c', wed(13, 50)), // 20분 지남: 아직 밀린 게 아니에요.
        task('d', wed(10), done: true),
        task('e', wed(17)), // 앞으로 할 일: 그대로, 자리를 피해요.
      ];
      final moves = replanRemaining(now: wed(14, 10), tasks: tasks, events: [event('학원', wed(15), wed(16))]);
      // 14:30은 c(13:50~14:50)와 겹쳐요. 15~16 학원, 16시 a, 17시 e, 18시 b.
      expect([for (final m in moves) (m.task.id, m.start)], [('a', wed(16)), ('b', wed(18))]);
      expect(moves.every((m) => !m.changesDay), isTrue);
      expect(moves.first.moved.movedFrom, isNull, reason: '같은 날 안에서 옮기면 날짜 기록은 없어요');
    });

    test('오늘 자리가 모자라면 다음 날 같은 시각 근처로', () {
      final tasks = [task('a', wed(9)), task('b', wed(10))];
      final moves = replanRemaining(now: wed(21, 40), tasks: tasks, events: const []);
      // 22~23시 한 자리만 남아요.
      expect([for (final m in moves) (m.task.id, m.day, m.start)], [('a', wed(0), wed(22)), ('b', thu(0), thu(10))]);
      expect(moves.last.moved.movedFrom, wed(0));
    });

    test('못 한 일 한 번에 다음 날로: 먼저 옮긴 할 일 자리도 피해요', () {
      final tasks = [task('a', wed(16)), task('b', wed(16, 30)), task('c', null, day: wed(0))];
      final moves = postponeAll(tasks, now: wed(22), events: const [], tasks: tasks);
      expect([for (final m in moves) (m.task.id, m.start)], [('a', thu(16)), ('b', thu(17)), ('c', null)]);
      expect(moves.every((m) => m.day == thu(0) && m.moved.movedFrom == wed(0)), isTrue);
    });

    test('30분이 안 됐어도 다음 일정이 시작된 지난 할 일은 밀린 할 일', () {
      // 10:00 a, 10:20 b. 10:21에는 b가 지금 할 일이고 a는 밀렸어요("지금 할 일" 고르기와 같은 기준).
      final tasks = [task('a', wed(10)), task('b', wed(10, 20))];
      expect([for (final t in overdueToday(tasks, wed(10, 21), events: const [])) t.id], ['a']);
      final moves = replanRemaining(now: wed(10, 21), tasks: tasks, events: const []);
      expect([for (final m in moves) m.task.id], ['a']);
      // 앱 일정 · 캘린더 일정이 시작돼도 마찬가지예요.
      final meeting = event('회의', wed(13, 15), wed(14));
      expect(
        [
          for (final t in overdueToday([task('c', wed(13))], wed(13, 16), events: [meeting])) t.id,
        ],
        ['c'],
      );
    });

    test('밀린 할 일이 없으면 아무것도 안 해요', () {
      expect(replanRemaining(now: wed(8), tasks: [task('a', wed(9))], events: const []), isEmpty);
    });
  });
}
