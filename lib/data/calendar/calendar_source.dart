import '../../domain/models.dart';

/// 휴대폰 캘린더를 읽을 수 있는 상태.
enum CalendarAccess {
  /// 아직 묻지 않았어요. 누르면 권한 창이 떠요.
  notAsked,

  /// 거절했어요. 다시 묻는 창이 안 떠서 설정 화면으로 보내요.
  denied,

  /// 읽을 수 있어요.
  granted,
}

/// 휴대폰 캘린더(안드로이드 캘린더, iOS 캘린더)에서 일정을 읽는 곳. 쓰지는 않아요.
///
/// 앱은 이 인터페이스만 써요. 테스트에서는 가짜로 바꿔 끼워요.
abstract interface class CalendarSource {
  Future<CalendarAccess> access();

  /// 권한 창을 띄우고 바뀐 상태를 돌려줘요.
  Future<CalendarAccess> requestAccess();

  /// 앱 설정 화면. 거절한 뒤에는 여기서만 다시 켤 수 있어요.
  Future<void> openSettings();

  /// [start] 이상 [end] 미만에 걸친 일정. 반복 일정은 회차마다 하나씩이에요.
  Future<List<CalendarEvent>> read(DateTime start, DateTime end);

  /// 일정 하나를 ID로 찾아요. 없으면 null.
  Future<CalendarEvent?> find(String id);
}
