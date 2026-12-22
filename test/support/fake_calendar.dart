import 'package:study_planner/data/calendar/calendar_source.dart';
import 'package:study_planner/data/reminders/reminder_scheduler.dart';
import 'package:study_planner/domain/models.dart';
import 'package:study_planner/domain/reminders.dart';

/// 테스트용 캘린더. [events]를 바꿔 끼워 일정이 옮겨진 상황을 만들어요.
class FakeCalendarSource implements CalendarSource {
  FakeCalendarSource({this.state = CalendarAccess.granted, List<CalendarEvent>? events, this.afterRequest})
    : events = events ?? [];

  CalendarAccess state;

  /// 권한 창에서 고를 결과. null이면 허용.
  CalendarAccess? afterRequest;
  List<CalendarEvent> events;

  /// [read]에 안 보이지만 ID로는 찾을 수 있는 일정(멀리 옮겨진 일정).
  Map<String, CalendarEvent> elsewhere = {};
  int requests = 0;
  int settingsOpened = 0;
  final reads = <(DateTime, DateTime)>[];

  @override
  Future<CalendarAccess> access() async => state;

  @override
  Future<CalendarAccess> requestAccess() async {
    requests++;
    return state = afterRequest ?? CalendarAccess.granted;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<List<CalendarEvent>> read(DateTime start, DateTime end) async {
    reads.add((start, end));
    if (state != CalendarAccess.granted) throw StateError('권한 없음');
    return [
      for (final e in events)
        if (e.start.isBefore(end) && e.end.isAfter(start)) e,
    ]..sort((a, b) => a.start.compareTo(b.start));
  }

  @override
  Future<CalendarEvent?> find(String id) async => events.where((e) => e.id == id).firstOrNull ?? elsewhere[id];
}

/// 테스트용 알림. 마지막으로 예약한 목록을 기억해요.
class FakeReminders implements ReminderScheduler {
  List<PlannedReminder> scheduled = [];
  int replaceCalls = 0;
  int permissionRequests = 0;
  final changedShown = <int>[];

  /// 휴대폰 설정에서 알림을 켰는지. 테스트에서 끌 수 있어요.
  bool? on = true;

  /// 권한 창에서 허용할지.
  bool allowOnRequest = true;

  @override
  Future<void> init() async {}

  /// 켜졌는지 확인하다 실패하는 기기.
  bool failEnabled = false;

  @override
  Future<bool?> enabled() async {
    if (failEnabled) throw StateError('알림 상태를 읽지 못함');
    return on;
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    on = allowOnRequest;
    return allowOnRequest;
  }

  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async {
    replaceCalls++;
    scheduled = [...reminders];
  }

  @override
  Future<void> showScheduleChanged(int count) async => changedShown.add(count);

  /// 알림에 적은 답을 처리한 결과 알림: (할 일, 제목, 본문, 버튼을 다시 붙였는지).
  final replyResults = <(String, String, String, bool)>[];

  @override
  Future<void> showReplyResult({
    required String taskId,
    required String title,
    required String body,
    bool retry = false,
  }) async => replyResults.add((taskId, title, body, retry));
}
