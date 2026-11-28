import 'package:material_ui/material_ui.dart';

import '../data/health/health_loader.dart';
import '../data/health/health_source.dart';
import '../domain/health_days.dart';
import '../features/home/home_state.dart';

/// 홈 화면에 보여 줄 값을 모으고, 건강앱 연결과 새로고침을 맡아요.
class HomeController extends ChangeNotifier {
  HomeController({required this.health, DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    _rebuild();
  }

  final HealthSource health;
  final DateTime Function() _clock;

  HealthAccess? _access;
  HealthSnapshot? _snapshot;
  bool _failed = false;
  bool _busy = false;
  late HomeViewData _data;

  HomeViewData get data => _data;
  HealthAccess? get access => _access;

  /// 건강앱 상태를 다시 확인하고, 읽을 수 있으면 다시 읽어요.
  Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    try {
      _access = await health.access();
      if (_access == HealthAccess.granted) {
        _snapshot = await loadHealthSnapshot(health, _clock());
      } else {
        _snapshot = null;
      }
      _failed = false;
    } catch (e, st) {
      // 읽지 못해도 앱은 계속 써요. 마지막으로 읽은 값이 있으면 그대로 둬요.
      _failed = true;
      debugPrint('건강 기록을 읽지 못했어요: $e\n$st');
    } finally {
      _busy = false;
      _rebuild();
    }
  }

  /// 컨디션이나 건강 타일을 눌렀을 때. 상태에 맞게 연결하거나 다시 읽어요.
  Future<void> connect() async {
    switch (_access) {
      case HealthAccess.needsInstall:
        await health.openInstall();
      case HealthAccess.needsPermission:
        try {
          _access = await health.requestAccess();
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
