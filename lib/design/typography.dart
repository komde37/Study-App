import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// 글씨 규칙. 한글은 기기 기본 글꼴, 숫자는 Space Grotesk.
/// 가장 작은 글씨는 12예요.
abstract final class AppType {
  static const numberFamily = 'SpaceGrotesk';
  static const minSize = 12.0;

  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.ink,
  }) {
    assert(size >= minSize, '12보다 작은 글씨는 쓰지 않아요');
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: 1.25,
      letterSpacing: size >= 19 ? -0.4 : 0,
    );
  }

  /// 숫자용. 가변 글꼴이라 굵기를 fontVariations로도 넘겨요.
  static TextStyle number(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color color = AppColors.ink,
  }) {
    assert(size >= minSize, '12보다 작은 글씨는 쓰지 않아요');
    return TextStyle(
      fontFamily: numberFamily,
      // Space Grotesk에는 한글이 없어요. "35분", "14–16시"의 한글은 기본 글꼴로 그려요.
      fontFamilyFallback: const ['Roboto', 'Apple SD Gothic Neo', 'sans-serif'],
      fontSize: size,
      fontWeight: weight,
      fontVariations: [FontVariation('wght', weight.value.toDouble())],
      color: color,
      height: 1.1,
    );
  }
}
