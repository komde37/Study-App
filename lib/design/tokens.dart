import 'package:material_ui/material_ui.dart';

/// 디자인 토큰. 화면 코드는 색과 크기를 여기서만 가져와요.
/// 값은 홈 타일 시안(캔버스 Home 아트보드)과 같아요.
abstract final class AppColors {
  static const background = Color(0xFFFFFFFF);
  static const tile = Color(0xFFF4F4F5);
  static const strong = Color(0xFF111111);
  static const ink = Color(0xFF111111);
  static const inkMuted = Color(0xFF6B6B6B);
  static const inkFaint = Color(0xFFA1A1AA);
  static const onStrong = Color(0xFFFFFFFF);
  static const onStrongMuted = Color(0xFFD4D4D8);
  static const track = Color(0xFFECECEE);
  static const trackOnStrong = Color(0xFF2A2A2A);
  static const barIdle = Color(0xFFD4D4D8);
  static const divider = Color(0xFFF0F0F0);
  static const sunday = Color(0xFFB4232A);

  /// 바로 봐야 하는 안내(일정 변경 알약 등). 국어 과목 색과 같은 진한 빨강이에요.
  static const alert = Color(0xFFB4232A);
}

/// 사용자가 고르는 포인트 색.
enum AccentColor {
  blue(Color(0xFF5B8CFF)),
  red(Color(0xFFFF5A5F)),
  purple(Color(0xFFA78BFA));

  const AccentColor(this.color);
  final Color color;
}

/// 과목 색. main은 글자·링·강조 타일, tint는 작은 타일 바탕.
class SubjectPalette {
  const SubjectPalette(this.main, this.tint);
  final Color main;
  final Color tint;
}

abstract final class SubjectPalettes {
  static const purple = SubjectPalette(Color(0xFF7C3AAE), Color(0xFFF3EDFA));
  static const blue = SubjectPalette(Color(0xFF2F5BD8), Color(0xFFEDF2FD));
  static const red = SubjectPalette(Color(0xFFB4232A), Color(0xFFFCEDEE));
  static const mono = SubjectPalette(Color(0xFF111111), Color(0xFFF4F4F5));

  static const all = [purple, blue, red, mono];
}

abstract final class AppRadius {
  static const bigTile = 24.0;
  static const smallTile = 20.0;
  static const pill = 999.0;
}

abstract final class AppSpace {
  /// 화면 좌우 여백.
  static const screenX = 16.0;

  /// 타일 사이 간격.
  static const gap = 10.0;

  /// 큰 덩어리 사이 간격.
  static const section = 14.0;

  /// 큰 타일 안쪽 여백.
  static const bigTilePadding = 14.0;

  /// 작은 타일 안쪽 여백.
  static const smallTilePadding = 10.0;
}

/// 화면 폭에서 타일 크기를 계산해요. 타일은 항상 정사각형이에요.
class TileGrid {
  const TileGrid(this.screenWidth);

  /// 지금 화면의 타일 격자. 화면 폭에서 왼쪽·오른쪽 안전 여백(가로 모드의 노치 등)을 뺀 폭으로 계산해요.
  ///
  /// 페이지 전체를 LayoutBuilder로 감싸지 않으려고 화면 크기에서 바로 구해요. 이 Flutter에서는 LayoutBuilder 안의
  /// 움직이는 위젯(굴러가는 시계 숫자 등)이 바뀔 때마다 페이지 전체를 다시 배치하고 다시 그려서 배터리를 써요.
  /// SafeArea 바깥(화면 위젯의 build)에서 불러야 해요. SafeArea 안에서는 여백이 이미 0이에요.
  factory TileGrid.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    return TileGrid(size.width - pad.left - pad.right);
  }
  final double screenWidth;

  double get _inner => screenWidth - AppSpace.screenX * 2;

  /// 2열 큰 타일 한 변.
  double get big => (_inner - AppSpace.gap) / 2;

  /// 4열 작은 타일 한 변.
  double get small => (_inner - AppSpace.gap * 3) / 4;
}
