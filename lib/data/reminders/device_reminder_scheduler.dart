import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../domain/reminders.dart';
import 'reminder_actions.dart';
import 'reminder_scheduler.dart';

/// flutter_local_notifications로 알림을 예약해요.
///
/// 시각은 UTC 순간으로 넘겨서 기기 시간대 데이터베이스가 없어도 정확한 순간에 울려요.
/// 안드로이드는 "정확한 알람" 권한 없이 쓰는 방식이라 몇 분 늦을 수 있어요.
///
/// 할 일 알림에는 시작 · 연기 · 완료 버튼이 있어요. 시작은 앱을 열고, 연기 · 완료는 앱을 열지 않고
/// [reminderActionInBackground]가 처리해요.
class DeviceReminderScheduler implements ReminderScheduler {
  DeviceReminderScheduler({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  /// 앱이 켜져 있을 때 누른 알림 버튼(시작 등). main에서 컨트롤러로 이어요.
  void Function(ReminderAction action, String taskId)? onAction;

  /// iOS 알림 종류(버튼 묶음) 이름.
  static const _taskCategory = 'task_start';

  static final _taskChannel = AndroidNotificationDetails(
    'task_start',
    '할 일 시작',
    channelDescription: '할 일을 시작할 시각에 알려요',
    importance: Importance.high,
    priority: Priority.high,
    category: AndroidNotificationCategory.reminder,
    color: const Color(0xFF111111),
    actions: [
      // 시작만 앱을 열어요(타이머를 보여 줘요).
      AndroidNotificationAction(ReminderAction.start.id, ReminderAction.start.label, showsUserInterface: true),
      AndroidNotificationAction(ReminderAction.postpone.id, ReminderAction.postpone.label),
      AndroidNotificationAction(ReminderAction.done.id, ReminderAction.done.label),
    ],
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
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('ic_stat_planner'),
        // 권한은 할 일에 시각을 처음 정할 때 따로 물어봐요.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(
              _taskCategory,
              actions: [
                DarwinNotificationAction.plain(
                  ReminderAction.start.id,
                  ReminderAction.start.label,
                  options: {DarwinNotificationActionOption.foreground},
                ),
                DarwinNotificationAction.plain(ReminderAction.postpone.id, ReminderAction.postpone.label),
                DarwinNotificationAction.plain(ReminderAction.done.id, ReminderAction.done.label),
              ],
            ),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: _onResponse,
      onDidReceiveBackgroundNotificationResponse: reminderActionInBackground,
    );
    _ready = true;
  }

  void _onResponse(NotificationResponse response) {
    final action = ReminderAction.fromId(response.actionId);
    final taskId = response.payload;
    if (action == null || taskId == null || taskId.isEmpty) return;
    onAction?.call(action, taskId);
  }

  /// 알림 버튼(시작)으로 앱을 열었으면 그 버튼과 할 일. 아니면 null.
  Future<({ReminderAction action, String taskId})?> launchAction() async {
    await init();
    final details = await _plugin.getNotificationAppLaunchDetails();
    final response = details?.notificationResponse;
    if (details?.didNotificationLaunchApp != true || response == null) return null;
    final action = ReminderAction.fromId(response.actionId);
    final taskId = response.payload;
    if (action == null || taskId == null || taskId.isEmpty) return null;
    return (action: action, taskId: taskId);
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
        notificationDetails: NotificationDetails(
          android: _taskChannel,
          iOS: const DarwinNotificationDetails(categoryIdentifier: _taskCategory),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.title,
        body: r.body,
        payload: r.taskId,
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
