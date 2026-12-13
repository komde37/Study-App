import Flutter
import UIKit
import flutter_local_notifications
import UserNotifications
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// 백그라운드 일정 확인 작업 이름. lib/app/background.dart의 iosScheduleCheckTask,
  /// Info.plist의 BGTaskSchedulerPermittedIdentifiers와 글자 하나까지 같아야 해요.
  private static let scheduleCheckTask = "kr.komde.studyPlanner.schedule-check"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 앱을 보고 있을 때도 할 일 알림이 뜨게 해요(flutter_local_notifications).
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate

    // 백그라운드 확인은 화면 없는 Flutter 엔진에서 돌아요.
    // 그 엔진도 캘린더·데이터베이스·알림 플러그인을 쓸 수 있게 등록해요.
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // 알림의 연기 · 완료 버튼도 앱을 열지 않고 화면 없는 엔진에서 처리해요(데이터베이스·캘린더·알림 플러그인 사용).
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    // BGTaskScheduler는 앱이 켜지는 이 순간(didFinishLaunching이 끝나기 전)에 작업을 등록해야 해요.
    // 이 앱은 UIScene을 써서 플러그인이 늦게 붙으므로 여기서 직접 등록해요(workmanager_apple 안내).
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: AppDelegate.scheduleCheckTask,
      earliestBeginInSeconds: NSNumber(value: 30 * 60)
    )
    WorkmanagerPlugin.registerLaunchHandlers()

    excludeAppDataFromBackup()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  /// 건강 기록 요약이 든 앱 데이터베이스(Documents 폴더)를 iCloud 백업에서 빼요.
  /// 안드로이드의 allowBackup="false"와 같은 뜻이에요(안내에 "휴대폰 밖으로 보내지 않아요"라고 적었어요).
  private func excludeAppDataFromBackup() {
    guard var documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
      return
    }
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? documents.setResourceValues(values)
  }
}
