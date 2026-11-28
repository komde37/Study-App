import 'package:material_ui/material_ui.dart';

import '../data/health/health_source.dart';
import '../data/health/health_sync.dart';
import '../domain/health_days.dart';
import '../features/home/home_state.dart';

/// 홈 화면에 보여 줄 값을 모으고, 건강앱 연결과 새로고침을 맡아요.
class HomeController extends ChangeNotifier {
  HomeController({required this.health, DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    _rebuild();
  }

  final HealthSync health;
  final DateTime Function() _clock;

  HealthAccess? _access;
  HealthSnapshot? _snapshot;
  bool _failed = false;
  Future<void>? _running;
  bool _again = false;
  late HomeViewData _data;

  HomeViewData get data => _data;
  HealthAccess? get access => _access;

  /// 건강앱 상태를 다시 확인하고, 읽을 수 있으면 다시 읽어요.
  ///
  /// 읽는 중에 또 부르면(권한 창에서 돌아올 때 등) 끝난 뒤 한 번 더 읽어서 마지막 상태를 놓치지 않아요.
  Future<void> refresh() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _refreshUntilSettled().whenComplete(() => _running = null);
  }

  Future<void> _refreshUntilSettled() async {
    do {
      _again = false;
      await _refreshOnce();
    } while (_again);
  }

  Future<void> _refreshOnce() async {
    try {
      _access = await health.source.access();
      if (_access == HealthAccess.granted) {
        // 저장해 둔 값을 먼저 보여 주고, 건강앱에서 새로 읽어 바꿔요.
        if (_snapshot == null) {
          _snapshot = await health.cached(_clock());
          if (_snapshot != null) _rebuild();
        }
        _snapshot = await health.sync(_clock());
      } else {
        _snapshot = null;
      }
      _failed = false;
    } catch (e, st) {
      // 읽지 못해도 앱은 계속 써요. 마지막으로 읽은 값이 있으면 그대로 둬요.
      _failed = true;
      debugPrint('건강 기록을 읽지 못했어요: $e\n$st');
    } finally {
      _rebuild();
    }
  }

  /// 컨디션이나 건강 타일을 눌렀을 때. 상태에 맞게 연결하거나 다시 읽어요.
  Future<void> connect() async {
    switch (_access) {
      case HealthAccess.needsInstall:
        await health.source.openInstall();
      case HealthAccess.needsPermission:
        try {
          _access = await health.source.requestAccess();
        } catch (e) {
          debugPrint('건강 권한을 요청하지 못했어요: $e');
        }
        await refresh();
      case HealthAccess.granted:
      case null:
        await refresh();
      case HealthAccess.unsupported:
        break;
    }
  }

  void _rebuild() {
    _data = HomeViewData.live(now: _clock(), healthAccess: _access, healthFailed: _failed, health: _snapshot);
    notifyListeners();
  }
}
