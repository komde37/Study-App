import 'dart:io' show Platform;

import 'package:health/health.dart';

import '../../domain/health_days.dart';
import 'health_source.dart';

/// 휴대폰의 건강앱에서 읽어요. 안드로이드는 Health Connect, iPhone은 Apple 건강이에요.
class DeviceHealthSource implements HealthSource {
  DeviceHealthSource([Health? health]) : _health = health ?? Health();

  final Health _health;
  Future<void>? _configured;

  static const _sleepStages = [
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_REM,
  ];

  /// 단계 없이 잠잔 구간만 있는 기록(안드로이드는 수면 세션, iOS는 침대에 있던 시간).
  static HealthDataType get _sleepWhole => Platform.isIOS ? HealthDataType.SLEEP_IN_BED : HealthDataType.SLEEP_SESSION;

  static HealthDataType get _hrv =>
      Platform.isIOS ? HealthDataType.HEART_RATE_VARIABILITY_SDNN : HealthDataType.HEART_RATE_VARIABILITY_RMSSD;

  static List<HealthDataType> get _rawTypes => [..._sleepStages, _sleepWhole, HealthDataType.WORKOUT, _hrv];

  static List<HealthDataType> get _allTypes => [..._rawTypes, HealthDataType.STEPS];

  Future<void> _ready() => _configured ??= _health.configure();

  @override
  Future<HealthAccess> access() async {
    await _ready();
    if (Platform.isAndroid) {
      final status = await _health.getHealthConnectSdkStatus();
      switch (status) {
        case HealthConnectSdkStatus.sdkAvailable:
          break;
        case HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired:
          return HealthAccess.needsInstall;
        case HealthConnectSdkStatus.sdkUnavailable:
        case null:
          return HealthAccess.unsupported;
      }
      // 사용자가 일부만 허용할 수 있어요. 하나라도 있으면 읽을 수 있어요.
      return (await _grantedOnAndroid()).isEmpty ? HealthAccess.needsPermission : HealthAccess.granted;
    }
    // iOS는 읽기 허용 여부를 알려 주지 않아요. 권한 창을 이미 봤는지만 알 수 있어요.
    final status = await _health.getRequestStatusForAuthorization(_allTypes, permissions: _readOnly(_allTypes));
    return status == HealthAuthorizationRequestStatus.unnecessary ? HealthAccess.granted : HealthAccess.needsPermission;
  }

  /// 항목마다 허용 여부를 물어볼 때 쓰는 종류. 수면 단계는 수면 세션과 같은 권한이에요.
  static HealthDataType _permissionType(HealthItem item) => switch (item) {
    HealthItem.sleep => HealthDataType.SLEEP_SESSION,
    HealthItem.workout => HealthDataType.WORKOUT,
    HealthItem.steps => HealthDataType.STEPS,
    HealthItem.hrv => _hrv,
  };

  Future<Set<HealthItem>> _grantedOnAndroid() async => {
    for (final item in HealthItem.values)
      if (await _health.hasPermissions([_permissionType(item)]) == true) item,
  };

  @override
  Future<Set<HealthItem>?> grantedItems() async {
    if (!Platform.isAndroid) return null;
    await _ready();
    if (await _health.getHealthConnectSdkStatus() != HealthConnectSdkStatus.sdkAvailable) return const {};
    return _grantedOnAndroid();
  }

  @override
  Future<HealthAccess> requestAccess() async {
    await _ready();
    final current = await access();
    final missing =
        current == HealthAccess.granted &&
        Platform.isAndroid &&
        (await _grantedOnAndroid()).length < HealthItem.values.length;
    if (current == HealthAccess.needsPermission || missing) {
      await _health.requestAuthorization(_allTypes, permissions: _readOnly(_allTypes));
    }
    return access();
  }

  @override
  Future<void> openInstall() async {
    await _ready();
    await _health.installHealthConnect();
  }

  @override
  Future<bool> disconnect() async {
    if (!Platform.isAndroid) return false;
    await _ready();
    await _health.revokePermissions();
    return true;
  }

  @override
  Future<List<HealthSample>> read(DateTime start, DateTime end) async {
    await _ready();
    final points = await _health.getHealthDataFromTypes(types: _rawTypes, startTime: start, endTime: end);
    final samples = <HealthSample>[
      for (final p in points)
        if (_kindOf(p.type) case final kind?) HealthSample(kind, p.dateFrom, p.dateTo, _numeric(p.value), p.sourceName),
    ];
    samples.addAll(await _hourlySteps(start, end));
    return samples;
  }

  /// 걸음은 건강앱이 폰과 워치의 중복을 걸러 준 시간별 합계로 읽어요.
  Future<List<HealthSample>> _hourlySteps(DateTime start, DateTime end) async {
    try {
      final points = await _health.getHealthIntervalDataFromTypes(
        startDate: start,
        endDate: end,
        types: const [HealthDataType.STEPS],
        interval: 3600,
      );
      return [
        for (final p in points) HealthSample(SampleKind.steps, p.dateFrom, p.dateTo, _numeric(p.value), p.sourceName),
      ];
    } on HealthException catch (e) {
      // 걸음 권한만 허용하지 않았으면 걸음 없이 나머지로 계산해요.
      if (e.errorCode == HealthErrorCode.permissionDenied) return const [];
      rethrow;
    }
  }

  static SampleKind? _kindOf(HealthDataType type) {
    if (_sleepStages.contains(type)) return SampleKind.asleep;
    if (type == HealthDataType.SLEEP_SESSION || type == HealthDataType.SLEEP_IN_BED) {
      return SampleKind.inBed;
    }
    if (type == HealthDataType.WORKOUT) return SampleKind.workout;
    if (type == HealthDataType.HEART_RATE_VARIABILITY_RMSSD || type == HealthDataType.HEART_RATE_VARIABILITY_SDNN) {
      return SampleKind.hrv;
    }
    return null;
  }

  static double _numeric(HealthValue value) => value is NumericHealthValue ? value.numericValue.toDouble() : 0;

  static List<HealthDataAccess> _readOnly(List<HealthDataType> types) =>
      List.filled(types.length, HealthDataAccess.READ);
}
