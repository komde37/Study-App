import 'package:flutter/services.dart' show DeviceOrientation, SystemChrome;
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/background.dart';
import 'app/home_controller.dart';
import 'data/calendar/device_calendar_source.dart';
import 'data/db/database.dart';
import 'data/health/device_health_source.dart';
import 'data/health/health_store.dart';
import 'data/health/health_sync.dart';
import 'data/reminders/device_reminder_scheduler.dart';
import 'data/study/study_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  final reminders = DeviceReminderScheduler();
  final controller = HomeController(
    health: HealthSync(source: DeviceHealthSource(), store: HealthStore(db)),
    study: StudyRepository(db),
    calendar: DeviceCalendarSource(),
    reminders: reminders,
  );
  // 앱이 켜져 있을 때 누른 알림 버튼(시작 · 연기 · 완료).
  reminders.onAction = controller.handleReminderAction;
  // 알림 준비가 끝난 뒤에 읽어야 첫 예약이 빠지지 않아요. 실패해도 앱은 열려요.
  reminders.init().catchError((Object e) => debugPrint('알림을 준비하지 못했어요: $e')).whenComplete(() async {
    await controller.refresh();
    // 알림의 "시작" 버튼으로 앱을 열었으면 그 할 일로 타이머를 재요.
    final opened = await reminders.launchAction().catchError((Object _) => null);
    if (opened != null) await controller.handleReminderAction(opened.action, opened.taskId);
  });
  registerBackgroundCheck();
  // 정사각형 타일을 폰 세로 화면에 맞춰 그려서, 눕혀도 세로로 둬요.
  SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
  runApp(StudyPlannerApp(controller: controller));
}
