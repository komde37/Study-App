package kr.komde.study_planner

import android.content.Intent
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Health Connect 권한 창을 띄우려면 FlutterFragmentActivity여야 해요.
// Health Connect 권한 화면의 "개인정보 처리방침" 링크로 열리면 Flutter에 알려서 안내 화면을 보여 줘요.
class MainActivity : FlutterFragmentActivity() {
    private var launchChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LAUNCH_CHANNEL)
        channel.setMethodCallHandler { call, result ->
            if (call.method == "launchAction") {
                result.success(intent?.action)
            } else {
                result.notImplemented()
            }
        }
        launchChannel = channel
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        launchChannel?.invokeMethod("opened", intent.action)
    }

    companion object {
        private const val LAUNCH_CHANNEL = "kr.komde.study_planner/launch"
    }
}
