import '../../domain/health_days.dart';

/// 건강앱을 쓸 수 있는 상태.
enum HealthAccess {
  /// 이 기기에서는 건강앱을 쓸 수 없어요(안드로이드 9 미만, 업무용 프로필 등).
  unsupported,

  /// 안드로이드 13 이하에서 Health Connect 앱을 설치하거나 업데이트해야 해요.
  needsInstall,

  /// 아직 읽기 권한을 받지 않았어요.
  needsPermission,

  /// 읽을 수 있어요. 일부 항목만 허용했어도 여기에 들어가요.
  granted,
}

/// 건강앱에서 읽는 항목. 안드로이드는 항목마다 따로 허용해요.
enum HealthItem { sleep, workout, steps, hrv }

/// [kind] 기록이 어느 항목의 권한으로 읽히는지.
HealthItem healthItemOf(SampleKind kind) => switch (kind) {
  SampleKind.asleep || SampleKind.inBed => HealthItem.sleep,
  SampleKind.workout => HealthItem.workout,
  SampleKind.steps => HealthItem.steps,
  SampleKind.hrv => HealthItem.hrv,
};

/// 건강앱(Health Connect, Apple 건강)에서 읽어 오는 곳.
///
/// 앱은 이 인터페이스만 써요. 테스트에서는 가짜로 바꿔 끼워요.
abstract interface class HealthSource {
  Future<HealthAccess> access();

  /// 읽기를 허용한 항목. iOS는 허용 여부를 알려 주지 않아서 null이에요.
  Future<Set<HealthItem>?> grantedItems();

  /// 권한 창을 띄우고 바뀐 상태를 돌려줘요. 안드로이드는 일부만 허용했을 때도 빠진 항목을 다시 물어요.
  Future<HealthAccess> requestAccess();

  /// Health Connect 설치 화면(플레이 스토어)을 열어요. 안드로이드 13 이하에서만 뜻이 있어요.
  Future<void> openInstall();

  /// 앱의 건강앱 읽기 권한을 끊어요. 안드로이드만 앱 안에서 끊을 수 있고, iOS는 false(설정 앱에서 끊어요).
  Future<bool> disconnect();

  /// [start]부터 [end]까지의 수면, 운동, 심박 변이 기록과 시간별 걸음 수.
  Future<List<HealthSample>> read(DateTime start, DateTime end);
}
