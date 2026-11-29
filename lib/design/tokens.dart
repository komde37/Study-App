import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// 홈 타일 시안에서 가져온 색. 화면에서는 이 이름으로만 써요(개발 준비서 "디자인 토큰").
abstract final class AppColors {
  static const background = Color(0xFFFFFFFF);
  static const tile = Color(0xFFF4F4F5);
  static const strong = Color(0xFF111111);
  static const text = Color(0xFF111111);
  static const subText = Color(0xFF6B6B6B);
  static const faint = Color(0xFFA1A1AA);
  static const line = Color(0xFFD4D4D8);
  static const ringTrack = Color(0xFFECECEE);
  static const darkRingTrack = Color(0xFF2A2A2A);
  static const onStrongSub = Color(0xFFD4D4D8);
  static const sunday = Color(0xFFB4232A);
  static const divider = Color(0xFFF0F0F0);

  /// 건강 원형 버튼이 "평소보다 좋음"일 때 채우는 색.
  static const good = Color(0xFF2F5BD8);
  static const onGoodSub = Color(0xFFE8EEFC);

  /// 포인트 색(사용자가 고름). 기본은 블루.
  static const accentBlue = Color(0xFF5B8CFF);
  static const accentRed = Color(0xFFFF5A5F);
  static const accentPurple = Color(0xFFA78BFA);
}

abstract final class AppRadius {
  static const big = 24.0;
  static const small = 20.0;
}

abstract final class AppSpace {
  static const gap = 10.0;
  static const side = 16.0;
}

/// 글꼴: 글은 Noto Sans KR, 숫자는 Space Grotesk. 최소 글씨 크기는 12예요.
abstract final class AppText {
  /// 테스트에서는 네트워크로 글꼴을 받지 않도록 false로 바꿔요.
  static bool useGoogleFonts = true;

  /// [useGoogleFonts]가 false일 때 쓸 글꼴 이름(스크린샷 테스트용). 기본은 기기 글꼴.
  static String? localBodyFamily;
  static String? localNumberFamily;

  static TextStyle body({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.text,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
  }) {
    final base = TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
      decorationColor: color,
      fontFamily: useGoogleFonts ? null : localBodyFamily,
    );
    return useGoogleFonts ? GoogleFonts.notoSansKr(textStyle: base) : base;
  }

  static TextStyle number({
    double size = 14,
    FontWeight weight = FontWeight.w700,
    Color color = AppColors.text,
    double? height,
    double? letterSpacing,
  }) {
    final base = TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
    if (!useGoogleFonts) {
      return base.copyWith(
        fontFamily: localNumberFamily,
        fontFamilyFallback: localBodyFamily == null ? null : [localBodyFamily!],
      );
    }
    // 숫자 글꼴에 없는 한글(분, 시)은 Noto Sans KR로 그려요.
    return GoogleFonts.spaceGrotesk(
      textStyle: base.copyWith(
        fontFamilyFallback: [GoogleFonts.notoSansKr().fontFamily!],
      ),
    );
  }
}

/// 한국어 제목이 단어 중간에서 줄바꿈되지 않게(CSS의 word-break: keep-all처럼)
/// 한 단어 안의 글자 사이에 보이지 않는 단어 결합 문자(U+2060)를 넣어요.
String keepAll(String text) => text
    .split(' ')
    .map((word) => word.runes.map(String.fromCharCode).join('⁠'))
    .join(' ');
