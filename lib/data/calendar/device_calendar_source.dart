import 'package:device_calendar_plus/device_calendar_plus.dart' as dc;

import '../../domain/models.dart';
import 'calendar_source.dart';

/// device_calendar_plus로 휴대폰 캘린더를 읽어요.
///
/// 안드로이드는 이 패키지가 읽기·쓰기 권한을 같이 요구해서 매니페스트에 둘 다 적었지만,
/// 앱은 일정을 읽기만 해요.
class DeviceCalendarSource implements CalendarSource {
  DeviceCalendarSource({dc.DeviceCalendar? plugin}) : _plugin = plugin ?? dc.DeviceCalendar.instance;

  final dc.DeviceCalendar _plugin;

  static CalendarAccess _map(dc.CalendarPermissionStatus s) => switch (s) {
    dc.CalendarPermissionStatus.granted => CalendarAccess.granted,
    dc.CalendarPermissionStatus.notDetermined => CalendarAccess.notAsked,
    // 쓰기만 허용, 거절, 기기 제한은 모두 읽을 수 없어요.
    dc.CalendarPermissionStatus.writeOnly ||
    dc.CalendarPermissionStatus.denied ||
    dc.CalendarPermissionStatus.restricted => CalendarAccess.denied,
  };

  @override
  Future<CalendarAccess> access() async => _map(await _plugin.hasPermissions());

  @override
  Future<CalendarAccess> requestAccess() async => _map(await _plugin.requestPermissions());

  @override
  Future<void> openSettings() => _plugin.openAppSettings();

  @override
  Future<List<CalendarEvent>> read(DateTime start, DateTime end) async {
    final events = await _plugin.listEvents(start, end);
    return [
      for (final e in events)
        if (e.status != dc.EventStatus.canceled) _event(e),
    ]..sort((a, b) => a.start.compareTo(b.start));
  }

  @override
  Future<CalendarEvent?> find(String id) async {
    try {
      final e = await _plugin.getEvent(id);
      return e == null || e.status == dc.EventStatus.canceled ? null : _event(e);
    } on dc.DeviceCalendarException catch (e) {
      if (e.errorCode == dc.DeviceCalendarError.notFound) return null;
      rethrow;
    }
  }

  static CalendarEvent _event(dc.Event e) => CalendarEvent(
    id: e.instanceId,
    title: e.title.trim().isEmpty ? '(제목 없음)' : e.title.trim(),
    start: e.startDate,
    end: e.endDate,
    allDay: e.isAllDay,
  );
}
