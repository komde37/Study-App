import 'package:flutter/services.dart';

/// 안드로이드에서 앱을 연 동작을 알려 줘요. Health Connect 권한 화면의 "개인정보 처리방침" 링크나
/// 권한 사용 내역에서 열리면 개인정보 처리 안내를 바로 보여 주는 데 써요.
abstract final class LaunchIntent {
  static const channel = MethodChannel('kr.komde.study_planner/launch');

  /// 개인정보 처리 안내를 보여 줘야 하는 동작.
  static const privacyActions = {
    'androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE',
    'android.intent.action.VIEW_PERMISSION_USAGE',
  };

  /// 앱을 처음 연 동작. iOS나 테스트처럼 채널이 없으면 null.
  static Future<String?> initial() async {
    try {
      return await channel.invokeMethod<String>('launchAction');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// 앱이 켜져 있을 때 다시 열린 동작을 받아요. null을 넘기면 그만 받아요.
  static void listen(void Function(String? action)? onOpened) {
    channel.setMethodCallHandler(
      onOpened == null
          ? null
          : (call) async {
              if (call.method == 'opened') onOpened(call.arguments as String?);
            },
    );
  }
}
