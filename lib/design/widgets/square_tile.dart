import 'package:material_ui/material_ui.dart';

/// 둥근 정사각형 타일. 홈 화면의 모든 칸이 이걸 써요.
class SquareTile extends StatelessWidget {
  const SquareTile({
    super.key,
    required this.size,
    required this.color,
    required this.radius,
    required this.padding,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderColor,
    this.semanticLabel,
    this.selected,
  });

  final double size;
  final Color color;
  final double radius;
  final double padding;
  final Widget child;
  final VoidCallback? onTap;

  /// 길게 누르기(예: 과목 고치기).
  final VoidCallback? onLongPress;
  final Color? borderColor;
  final String? semanticLabel;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: borderColor == null ? BorderSide.none : BorderSide(color: borderColor!, width: 2),
    );
    final body = SizedBox.square(
      dimension: size,
      child: Padding(padding: EdgeInsets.all(padding), child: child),
    );
    final interactive = onTap != null || onLongPress != null;
    return Semantics(
      button: interactive,
      selected: selected,
      label: semanticLabel,
      container: true,
      child: Material(
        color: color,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: interactive ? InkWell(onTap: onTap, onLongPress: onLongPress, child: body) : body,
      ),
    );
  }
}
