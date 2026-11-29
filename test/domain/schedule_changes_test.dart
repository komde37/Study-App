import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/domain/focus_window.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/domain/schedule_changes.dart';

void main() {
  DateTime t(int day, int h, [int m = 0]) => DateTime(2026, 11, day, h, m);
  final now = t(28, 9);
  final from = DateTime(2026, 11, 28);
  final to = DateTime(2026, 12, 5);

  CalendarEvent class14([DateTime? start, String id = 'ev1']) {
    final s = start ?? t(28, 14);
    return CalendarEvent(id: id, title: '학원 수업', start: s, end: s.add(const Duration(hours: 2)));
  }

  /// 수업(14시) 끝나고 30분 뒤(16:30)에 복습. 일정 시작보다 150분 뒤예요.
  StudyTask review({
    String id = 'r1',
    DateTime? eventStart,
    String eventId = 'ev1',
    DateTime? start,
    bool done = false,
  }) => StudyTask(
    id: id,
    subjectId: 'law',
    title: '수업 복습',
    day: DateTime(2026, 11, 28),
    start: start ?? t(28, 16, 30),
    done: done,
    link: EventLink(eventId: eventId, eventStart: eventStart ?? t(28, 14), eventTitle: '학원 수업'),
  );

  List<ScheduleChange> detect(
    List<StudyTask> tasks,
    List<CalendarEvent> events, {
    FocusWindow? focus,
    Map<String, CalendarEvent?> lookup = const {},
  }) => detectScheduleChanges(tasks: tasks, events: events, from: from, to: to, now: now, focus: focus, lookup: lookup);

  test('일정이 그대로면 바뀐 게 없어요', () {
    expect(detect([review()], [class14()]), isEmpty);
  });

  test('일정이 1시간 늦춰지면 할 일도 같은 차이(시작 150분 뒤)로 따라가요', () {
    final changes = detect([review()], [class14(t(28, 15))]);
    final moved = changes.single as EventMoved;
    expect(moved.followStart, t(28, 17, 30));
    expect(moved.lateNight, isFalse);
    expect(moved.choices, [ChangeChoice.follow, ChangeChoice.keep]);
  });

  test('다른 날로 옮겨져도 따라가요', () {
    final moved = detect([review()], [class14(t(30, 10))]).single as EventMoved;
    expect(moved.followStart, t(30, 12, 30));
  });

  test('일정을 못 찾으면 없어진 것으로 보고, 그대로 두기를 먼저 골라 둬요', () {
    final gone = detect([review()], const []).single;
    expect(gone, isA<EventGone>());
    expect(gone.choices.first, ChangeChoice.keep);
  });

  test('7일 밖으로 옮겨진 일정은 ID로 다시 찾은 것을 써요', () {
    final far = class14(t(28, 14).add(const Duration(days: 10)));
    final moved = detect([review()], const [], lookup: {'ev1': far}).single as EventMoved;
    expect(moved.event.start, far.start);
  });

  test('늦은 밤(22시 이후)으로 밀리면 다음 날 집중 시간대로 옮기자고 해요', () {
    final moved = detect([review()], [class14(t(28, 20))], focus: const FocusWindow(9, 11)).single as EventMoved;
    expect(moved.followStart, t(28, 22, 30));
    expect(moved.nextDayStart, t(29, 9));
    expect(moved.choices.first, ChangeChoice.nextDay);
  });

  test('집중 시간대가 없으면 다음 날 원래 할 일 시각으로', () {
    final moved = detect([review()], [class14(t(28, 21))]).single as EventMoved;
    expect(moved.nextDayStart, t(29, 16, 30));
  });

  test('자정을 넘겨 새벽으로 밀리면 그날 아침이 다음 날이에요', () {
    expect(nextDaySlot(t(29, 1), original: t(28, 16, 30)), t(29, 16, 30));
    expect(nextDaySlot(t(29, 1), original: t(28, 23)), t(29, 9));
  });

  test('늦은 밤이라도 더 이르게 당겨진 거면 그대로 따라가요', () {
    final task = review(start: t(28, 23, 30), eventStart: t(28, 21));
    final moved = detect([task], [class14(t(28, 20))]).single as EventMoved;
    expect(moved.followStart, t(28, 22, 30));
    expect(moved.lateNight, isFalse);
  });

  test('한 일, 일정이 없는 할 일, 창 밖 일정, 다 지난 일은 묻지 않아요', () {
    final done = review(id: 'done', done: true);
    final plain = StudyTask(id: 'plain', subjectId: 'law', title: '단어', start: t(28, 10));
    final later = review(id: 'later', eventStart: t(28, 14).add(const Duration(days: 8)));
    final past = review(id: 'past', eventStart: t(28, 7), start: t(28, 8));
    expect(detect([done, plain, later, past], const []), isEmpty);
  });

  test('반복 일정 회차를 옮기면 ID가 바뀌어도 같은 반복 일정의 가까운 회차를 찾아요', () {
    final task = review(eventId: 'series@1764306000000');
    final events = [
      CalendarEvent(id: 'series@1764219600000', title: '학원 수업', start: t(27, 14), end: t(27, 16)),
      CalendarEvent(id: 'series@1764313200000', title: '학원 수업', start: t(28, 16), end: t(28, 18)),
      CalendarEvent(id: 'series@1764392400000', title: '학원 수업', start: t(29, 14), end: t(29, 16)),
    ];
    final moved = detect([task], events).single as EventMoved;
    expect(moved.event.start, t(28, 16));
    expect(moved.followStart, t(28, 18, 30));
  });

  test('반복 일정에서 12시간 안에 회차가 없으면 없어진 것', () {
    final task = review(eventId: 'series@1764306000000');
    final events = [CalendarEvent(id: 'series@x', title: '학원 수업', start: t(29, 14), end: t(29, 16))];
    expect(detect([task], events).single, isA<EventGone>());
  });

  test('변경 묶음 서명은 순서와 관계없이 같아요', () {
    final a = detect([review(id: 'a'), review(id: 'b')], [class14(t(28, 15))]);
    expect(changesSignature(a), changesSignature(a.reversed.toList()));
    expect(changesSignature(a), isNot(changesSignature(detect([review(id: 'a')], [class14(t(28, 15))]))));
    expect(changesSignature(const []), '');
  });

  test('종일 일정은 지금 할 일과 겹치는지 보지 않아요', () {
    final allDay = CalendarEvent(
      id: 'h',
      title: '휴일',
      start: DateTime(2026, 11, 28),
      end: DateTime(2026, 11, 29),
      allDay: true,
    );
    expect(allDay.contains(t(28, 10)), isFalse);
    expect(allDay.touches(DateTime(2026, 11, 28)), isTrue);
    expect(allDay.touches(DateTime(2026, 11, 29)), isFalse);
  });

  test('할 일 시각을 고치면 일정과의 차이도 같이 바뀌어요', () {
    final task = review();
    expect(task.link!.offsetOf(task), const Duration(minutes: 150));
    final edited = task.copyWith(start: t(28, 13, 30));
    expect(edited.link!.offsetOf(edited), const Duration(minutes: -30));
    final moved = detect([edited], [class14(t(28, 15))]).single as EventMoved;
    expect(moved.followStart, t(28, 14, 30));
  });
}
