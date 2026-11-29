import 'dart:io' show Platform;

import 'package:health/health.dart';

import '../domain/health_summary.dart';

/// 건강앱을 쓸 수 있는 상태.
enum HealthAccess {
  /// 아직 확인 전.
  unknown,

  /// 이 기기에서는 Health Connect를 쓸 수 없어요(안드로이드 9 미만, 업무 프로필 등).
  unavailable,

  /// Health Connect 앱 설치·업데이트가 필요해요(안드로이드 13 이하).
  needsInstall,

  /// 쓸 수 있지만 아직 읽기 권한이 없어요.
  notConnected,

  /// 읽기 권한이 있어요.
  connected,
}

/// 건강앱과 이야기하는 부분. 테스트에서는 가짜로 바꿔 끼워요.
abstract class HealthGateway {
  Future<HealthAccess> access({required bool askedBefore});
  Future<bool> connect();
  Future<void> install();
  Future<List<HealthRecord>> read(DateTime from, DateTime to);
}

/// health 패키지로 Health Connect(안드로이드)·HealthKit(iOS)을 읽어요. 쓰기는 하지 않아요.
class DeviceHealthGateway implements HealthGateway {
  final Health _health = Health();
  bool _configured = false;

  List<HealthDataType> get _types => Platform.isIOS
      ? const [
          HealthDataType.SLEEP_ASLEEP,
          HealthDataType.WORKOUT,
          HealthDataType.STEPS,
          HealthDataType.HEART_RATE_VARIABILITY_SDNN,
        ]
      : const [
          HealthDataType.SLEEP_SESSION,
          HealthDataType.WORKOUT,
          HealthDataType.STEPS,
          HealthDataType.HEART_RATE_VARIABILITY_RMSSD,
        ];

  Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  @override
  Future<HealthAccess> access({required bool askedBefore}) async {
    await _configure();
    if (Platform.isAndroid) {
      final status = await _health.getHealthConnectSdkStatus();
      if (status == HealthConnectSdkStatus.sdkUnavailable) {
        return HealthAccess.unavailable;
      }
      if (status ==
          HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired) {
        return HealthAccess.needsInstall;
      }
    }
    final granted = await _health.hasPermissions(
      _types,
      permissions: [for (final _ in _types) HealthDataAccess.READ],
    );
    // iOS는 읽기 권한을 알려 주지 않아서(null) 한 번 물어봤으면 연결된 것으로 봐요.
    if (granted == true || (granted == null && askedBefore)) {
      return HealthAccess.connected;
    }
    return HealthAccess.notConnected;
  }

  @override
  Future<bool> connect() async {
    await _configure();
    return _health.requestAuthorization(
      _types,
      permissions: [for (final _ in _types) HealthDataAccess.READ],
    );
  }

  @override
  Future<void> install() => _health.installHealthConnect();

  @override
  Future<List<HealthRecord>> read(DateTime from, DateTime to) async {
    await _configure();
    final points = await _health.getHealthDataFromTypes(
      types: _types,
      startTime: from,
      endTime: to,
    );
    final records = <HealthRecord>[];
    for (final p in _health.removeDuplicates(points)) {
      final value = p.value is NumericHealthValue
          ? (p.value as NumericHealthValue).numericValue.toDouble()
          : 0.0;
      final kind = switch (p.type) {
        HealthDataType.SLEEP_SESSION ||
        HealthDataType.SLEEP_ASLEEP => HealthKind.sleep,
        HealthDataType.WORKOUT => HealthKind.exercise,
        HealthDataType.STEPS => HealthKind.steps,
        HealthDataType.HEART_RATE_VARIABILITY_RMSSD ||
        HealthDataType.HEART_RATE_VARIABILITY_SDNN => HealthKind.hrv,
        _ => null,
      };
      if (kind != null) {
        records.add(HealthRecord(kind, p.dateFrom, p.dateTo, value));
      }
    }
    return records;
  }
}
