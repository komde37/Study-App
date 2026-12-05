import 'dart:async';

import 'package:flutter/services.dart' show DeviceOrientation, SystemChrome;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'app/account_controller.dart';
import 'app/app.dart';
import 'app/background.dart';
import 'app/home_controller.dart';
import 'app/server_config.dart';
import 'data/account/account_service.dart';
import 'data/ai/reason_client.dart';
import 'data/calendar/device_calendar_source.dart';
import 'data/db/database.dart';
import 'data/health/device_health_source.dart';
import 'data/health/health_store.dart';
import 'data/health/health_sync.dart';
import 'data/reminders/device_reminder_scheduler.dart';
import 'data/study/study_repository.dart';
import 'data/sync/supabase_remote.dart';
import 'data/sync/sync_engine.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = AppDatabase();
  final study = StudyRepository(db);
  final reminders = DeviceReminderScheduler();
  final account = await _account(db, study);
  final controller = HomeController(
    health: HealthSync(source: DeviceHealthSource(), store: HealthStore(db)),
    study: study,
    calendar: DeviceCalendarSource(),
    reminders: reminders,
    account: account,
  );
  // 앱이 켜져 있을 때 누른 알림 버튼(시작 · 연기 · 완료).
  reminders.onAction = controller.handleReminderAction;
  // 알림 준비가 끝난 뒤에 읽어야 첫 예약이 빠지지 않아요. 실패해도 앱은 열려요.
  reminders.init().catchError((Object e) => debugPrint('알림을 준비하지 못했어요: $e')).whenComplete(() async {
    await account?.start();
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

/// 서버 주소가 있는 빌드면 계정 · 동기화 · AI를 준비해요. 없거나 준비하다 실패하면 null(폰 안에서만 돌아요).
Future<AccountController?> _account(AppDatabase db, StudyRepository study) async {
  if (!ServerConfig.enabled) return null;
  try {
    await Supabase.initialize(url: ServerConfig.url, publishableKey: ServerConfig.publishableKey);
  } catch (e) {
    debugPrint('서버를 준비하지 못했어요: $e');
    return null;
  }
  final client = Supabase.instance.client;
  return AccountController(
    service: SupabaseAccountService(client),
    study: study,
    sync: (user) => SyncEngine(db, SupabaseSyncRemote(client)).sync(userId: user),
    reasons: SupabaseReasonClient(client),
  );
}
