import 'package:material_ui/material_ui.dart';

import '../domain/health_summary.dart';
import 'app_database.dart';
import 'health_gateway.dart';

/// 건강앱 연결 상태와 읽어 온 값. 연결 전에는 홈이 예시 값을 써요.
class HealthController extends ChangeNotifier {
  HealthController({
    required this.gateway,
    required this.db,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final HealthGateway gateway;
  final AppDatabase db;
  final DateTime Function() _clock;

  HealthAccess access = HealthAccess.unknown;
  bool busy = false;
  DateTime? syncedAt;
  HealthForHome? data;
  String? error;

  /// 건강앱 값이 실제로 들어와 있는지.
  bool get isLive => access == HealthAccess.connected && data != null;

  Future<bool> _askedBefore() async {
    final row = await (db.select(
      db.settings,
    )..where((s) => s.key.equals('healthAsked'))).getSingleOrNull();
    return row?.value == 'on';
  }

  Future<void> init() => _run(() async {
    access = await gateway.access(askedBefore: await _askedBefore());
    if (access == HealthAccess.connected) await _read();
  });

  Future<void> connect() => _run(() async {
    await db
        .into(db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(key: 'healthAsked', value: 'on'),
        );
    await gateway.connect();
    access = await gateway.access(askedBefore: true);
    if (access == HealthAccess.connected) await _read();
  });

  Future<void> install() => _run(() async {
    await gateway.install();
    access = await gateway.access(askedBefore: await _askedBefore());
  });

  Future<void> refresh() => _run(_read);

  Future<void> _read() async {
    final now = _clock();
    final from = DateTime(now.year, now.month, now.day - 29);
    final records = await gateway.read(from, now);
    data = summarizeForHome(records, now);
    syncedAt = now;
  }

  Future<void> _run(Future<void> Function() body) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await body();
    } catch (e) {
      error = '건강 데이터를 읽지 못했어요. 잠시 뒤 다시 해 주세요.';
      // 상태 확인부터 실패하면(예: iOS에서 HealthKit 권한 설정이 빠진 빌드) 연결할 수 없는 것으로 보여요.
      if (access == HealthAccess.unknown) access = HealthAccess.unavailable;
      debugPrint('health error: $e');
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
