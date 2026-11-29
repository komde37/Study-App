import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:workmanager/workmanager.dart';

import '../data/calendar/calendar_source.dart';
import '../data/calendar/device_calendar_source.dart';
import '../data/calendar/schedule_scan.dart';
import '../data/db/database.dart';
import '../data/reminders/device_reminder_scheduler.dart';
import '../data/reminders/reminder_scheduler.dart';
import '../data/study/study_repository.dart';
import '../domain/schedule_changes.dart';

/// 백그라운드에서 일정 변경을 확인하는 작업 이름(안드로이드 WorkManager).
const scheduleCheckTask = 'schedule-check';

/// iOS의 같은 작업 이름(BGTaskScheduler, 번들 ID kr.komde.studyPlanner 아래). Info.plist의 BGTaskSchedulerPermittedIdentifiers,
/// AppDelegate.swift의 등록과 글자 하나까지 같아야 해요.
const iosScheduleCheckTask = 'kr.komde.studyPlanner.schedule-check';

/// 안드로이드는 주기 작업이 15분보다 짧을 수 없어요. 배터리를 생각해서 30분마다 해요.
/// iOS는 언제 돌릴지 시스템이 정하고, 우리는 "30분 뒤부터 돌려도 돼요"만 알려요.
const scheduleCheckEvery = Duration(minutes: 30);

/// 같은 변경을 두 번 알리지 않으려고 마지막으로 알린 것을 적어 둬요.
const notifiedChangesKey = 'schedule.notified';

/// 앱을 열 때 한 번 불러서 백그라운드 확인을 등록해요.
///
/// - 안드로이드: 30분 주기 작업. 이미 있으면 그대로 둬요.
/// - iOS: 앱 새로 고침 작업(BGAppRefreshTask). 실행 시각은 iOS가 사용 습관을 보고 정해요.
///   iOS 쪽 설정(Info.plist의 허용 이름·백그라운드 모드, AppDelegate의 등록)은 iOS 브랜치의 ios/ 폴더에 있어요.
Future<void> registerBackgroundCheck() async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  try {
    await Workmanager().initialize(backgroundDispatcher);
    if (Platform.isIOS) {
      await Workmanager().registerPeriodicTask(
        iosScheduleCheckTask,
        iosScheduleCheckTask,
        initialDelay: scheduleCheckEvery,
      );
    } else {
      await Workmanager().registerPeriodicTask(
        scheduleCheckTask,
        scheduleCheckTask,
        frequency: scheduleCheckEvery,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    }
  } catch (e, st) {
    debugPrint('백그라운드 확인을 등록하지 못했어요: $e\n$st');
  }
}

/// 백그라운드 작업이 시작하는 곳. 앱 화면 없이 따로 돌아요.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    final db = AppDatabase();
    try {
      await runBackgroundCheck(
        calendar: DeviceCalendarSource(),
        study: StudyRepository(db),
        reminders: DeviceReminderScheduler(),
        now: DateTime.now(),
      );
      return true;
    } catch (e, st) {
      debugPrint('백그라운드 확인 실패: $e\n$st');
      return false;
    } finally {
      await db.close();
    }
  });
}

/// 캘린더를 다시 읽어서 바뀐 일정이 있으면 알림을 하나 띄우고, 가까운 3일치 알림을 다시 채워요.
///
/// 할 일 시각은 여기서 바꾸지 않아요. 앱을 열면 일정 변경 화면에서 사용자가 골라요.
Future<void> runBackgroundCheck({
  required CalendarSource calendar,
  required StudyRepository study,
  required ReminderScheduler reminders,
  required DateTime now,
}) async {
  final state = await study.load(now);
  if (await calendar.access() == CalendarAccess.granted) {
    final scan = await scanSchedule(calendar: calendar, study: study, now: now);
    if (scan.changes.isNotEmpty) {
      final signature = changesSignature(scan.changes);
      if (await study.setting(notifiedChangesKey) != signature) {
        await reminders.showScheduleChanged(scan.changes.length);
        await study.setSetting(notifiedChangesKey, signature);
      }
    }
  }
  await reminders.replaceAll(await planUpcomingReminders(study: study, subjects: state.subjects, now: now));
}
