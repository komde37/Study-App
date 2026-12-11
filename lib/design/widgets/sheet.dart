import 'dart:math' as math;

import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../tokens.dart';
import '../typography.dart';

/// 아래에서 올라오는 편집 창. 흰 바탕, 위쪽 모서리만 둥글어요.
Future<T?> showAppSheet<T>(BuildContext context, {required String title, required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.bigTile))),
    // 길게 미끄러지듯 올라오고 닫을 땐 빠르게 내려가요. 올라오는 동안 뒤 화면은 살짝 물러나요.
    sheetAnimationStyle: AnimationStyle(
      duration: Motion.of(context, const Duration(milliseconds: 460)),
      reverseDuration: Motion.of(context, const Duration(milliseconds: 260)),
      curve: Motion.emphasized,
      reverseCurve: Curves.easeIn,
    ),
    // 키보드가 열리면 그 위로, 아니면 휴대폰 아래 탐색 막대(제스처·버튼) 위로 올려요.
    builder: (context) => _SheetBody(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: math.max(MediaQuery.viewInsetsOf(context).bottom, MediaQuery.viewPaddingOf(context).bottom),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpace.screenX, 20, AppSpace.screenX, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: AppType.text(22, weight: FontWeight.w800)),
              const SizedBox(height: 16),
              builder(context),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 시트가 열릴 때 뒤 화면 깊이감(SheetDepth)을 연결해요.
class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    SheetDepth.attach(context);
    return child;
  }
}

/// 편집 창이 돌려주는 결과: 저장하거나 지우거나. 그냥 닫으면 null이에요.
sealed class SheetResult<T> {
  const SheetResult();
}

final class Saved<T> extends SheetResult<T> {
  const Saved(this.value);
  final T value;
}

final class Deleted<T> extends SheetResult<T> {
  const Deleted();
}

/// 회색 타일 바탕의 입력 칸.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.hint,
    this.autofocus = false,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.textInputAction,
    this.keyboardType,
    this.autofillHints,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String hint;
  final bool autofocus;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;

  /// 이메일, 메일로 받은 코드처럼 키보드가 채워 줄 수 있는 값.
  final Iterable<String>? autofillHints;

  /// 넣은 글을 거르는 규칙. 글자 수 제한([maxLength])보다 먼저 걸러요.
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      textInputAction: textInputAction,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      autofocus: autofocus,
      inputFormatters: inputFormatters,
      maxLength: maxLength,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: AppType.text(17, weight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppType.text(17, color: AppColors.inkFaint),
        counterText: '',
        filled: true,
        fillColor: AppColors.tile,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.smallTile),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

/// 이름표가 붙은 한 묶음(예: "분류", "시간").
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      text,
      style: AppType.text(13, weight: FontWeight.w700, color: AppColors.inkMuted),
    ),
  );
}

/// 둥근 알약 모양 선택지.
class PillChoice extends StatelessWidget {
  const PillChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = AppColors.strong,
    this.tint = AppColors.tile,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;
  final Color tint;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? color : tint,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: selected ? AppColors.onStrong : color),
                  const SizedBox(width: 4),
                ],
                // 캘린더 일정 이름처럼 긴 글자는 한 줄에서 말줄임해요(창 너비를 넘지 않게).
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.text(14, weight: FontWeight.w700, color: selected ? AppColors.onStrong : color),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 검은 큰 버튼. [danger]면 빨간 글씨의 회색 버튼, [quiet]면 검은 글씨의 회색 버튼이에요.
class AppButton extends StatelessWidget {
  const AppButton({super.key, required this.label, required this.onPressed, this.danger = false, this.quiet = false});

  final String label;
  final VoidCallback? onPressed;
  final bool danger;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    // 높이는 52 이상. "한 번 더 누르면 지워요"처럼 긴 글이 큰 글씨에서 두 줄이 되면 버튼이 늘어나요(잘리지 않게).
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Material(
        color: danger || quiet ? AppColors.tile : (enabled ? AppColors.strong : AppColors.barIdle),
        borderRadius: BorderRadius.circular(AppRadius.smallTile),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.smallTile),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Center(
              heightFactor: 1,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppType.text(
                  17,
                  weight: FontWeight.w800,
                  color: danger ? AppColors.sunday : (quiet ? AppColors.ink : AppColors.onStrong),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
