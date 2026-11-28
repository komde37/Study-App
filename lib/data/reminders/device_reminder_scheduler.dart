import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../domain/reminders.dart';
import 'reminder_scheduler.dart';

/// flutter_local_notifications로 알림을 예약해요.
///
/// 시각은 UTC 순간으로 넘겨서 기기 시간대 데이터베이스가 없어도 정확한 순간에 울려요.
/// 안드로이드는 "정확한 알람" 권한 없이 쓰는 방식이라 몇 분 늦을 수 있어요.
class DeviceReminderScheduler implements ReminderScheduler {
  DeviceReminderScheduler({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  static const _taskChannel = AndroidNotificationDetails(
    'task_start',
    '할 일 시작',
    channelDescription: '할 일을 시작할 시각에 알려요',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
    color: Color(0xFF111111),
  );

  static const _changeChannel = AndroidNotificationDetails(
    'schedule_change',
    '일정 변경',
    channelDescription: '캘린더 일정이 바뀌어 할 일을 옮길지 물어봐요',
    importance: Importance.defaultImportance,
    color: Color(0xFF111111),
  );

  @override
  Future<void> init() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_planner'),
        // 권한은 할 일에 시각을 처음 정할 때 따로 물어봐요.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  @override
  Future<bool> requestPermission() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return await ios.requestPermissions(alert: true, sound: true) ?? false;
    return false;
  }

  @override
  Future<bool?> enabled() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return android.areNotificationsEnabled();
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return (await ios.checkPermissions())?.isEnabled;
    return null;
  }

  @override
  Future<void> replaceAll(List<PlannedReminder> reminders) async {
    await init();
    await _plugin.cancelAllPendingNotifications();
    final now = DateTime.now();
    for (final r in reminders) {
      if (!r.at.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: r.id,
        scheduledDate: tz.TZDateTime.from(r.at.toUtc(), tz.UTC),
        notificationDetails: const NotificationDetails(android: _taskChannel, iOS: DarwinNotificationDetails()),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
      );
    }
  }

  @override
  Future<void> showScheduleChanged(int count) async {
    await init();
    await _plugin.show(
      id: scheduleChangedNotificationId,
      title: '캘린더 일정이 바뀌었어요',
      body: '붙어 있는 할 일 $count개를 옮길지 골라 주세요',
      notificationDetails: const NotificationDetails(android: _changeChannel, iOS: DarwinNotificationDetails()),
    );
  }
}
