import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.strong,
    brightness: Brightness.light,
    surface: AppColors.background,
  ).copyWith(primary: AppColors.strong, onPrimary: AppColors.onStrong);
  // 고른 칸은 검은 바탕에 흰 글씨, 나머지는 회색 타일. 시계·달력 창도 앱과 같은 흑백으로 맞춰요.
  Color pick(Set<WidgetState> s, Color selected, Color other) => s.contains(WidgetState.selected) ? selected : other;
  final fill = WidgetStateColor.resolveWith((s) => pick(s, AppColors.strong, AppColors.tile));
  final text = WidgetStateColor.resolveWith((s) => pick(s, AppColors.onStrong, AppColors.ink));
  // 달력에서 고를 수 없는 날(시험 날짜는 오늘 전으로 못 골라요)은 흐리게.
  final dayText = WidgetStateColor.resolveWith(
    (s) => s.contains(WidgetState.disabled) ? AppColors.inkFaint : pick(s, AppColors.onStrong, AppColors.ink),
  );
  final dialogShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.bigTile));
  final cancel = TextButton.styleFrom(foregroundColor: AppColors.inkMuted);
  final confirm = TextButton.styleFrom(foregroundColor: AppColors.ink);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    splashFactory: InkRipple.splashFactory,
    // 글꼴 바탕은 OS를 따라요: 안드로이드는 Roboto 계열, iOS는 시스템 글꼴(San Francisco, 한글은 Apple SD Gothic Neo).
    textTheme: (defaultTargetPlatform == TargetPlatform.iOS ? Typography.blackCupertino : Typography.blackMountainView)
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: AppColors.background,
      shape: dialogShape,
      hourMinuteColor: fill,
      hourMinuteTextColor: text,
      hourMinuteShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.smallTile)),
      dayPeriodColor: fill,
      dayPeriodTextColor: text,
      dayPeriodBorderSide: BorderSide.none,
      dialBackgroundColor: AppColors.tile,
      dialHandColor: AppColors.strong,
      dialTextColor: text,
      entryModeIconColor: AppColors.inkMuted,
      cancelButtonStyle: cancel,
      confirmButtonStyle: confirm,
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: AppColors.background,
      shape: dialogShape,
      headerBackgroundColor: AppColors.background,
      headerForegroundColor: AppColors.ink,
      dayBackgroundColor: WidgetStateColor.resolveWith((s) => pick(s, AppColors.strong, Colors.transparent)),
      dayForegroundColor: dayText,
      todayBorder: const BorderSide(color: AppColors.strong),
      yearBackgroundColor: WidgetStateColor.resolveWith((s) => pick(s, AppColors.strong, Colors.transparent)),
      yearForegroundColor: dayText,
      cancelButtonStyle: cancel,
      confirmButtonStyle: confirm,
    ),
  );
}
