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

/// 작은 타일 아래쪽 값과 이름 묶음. 큰 글씨 설정에서 칸이 모자라면 넘치지 않게 통째로 줄여요.
class TileFooter extends StatelessWidget {
  const TileFooter({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.bottomLeft,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ),
    );
  }
}

/// 폭은 [width]로 두고(글이 그 폭에서 줄을 바꿔요), 높이가 모자라면 통째로 줄여요. 큰 글씨 설정용.
class ScaleDownBox extends StatelessWidget {
  const ScaleDownBox({super.key, required this.width, required this.child, this.alignment = Alignment.center});
  final double width;
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: SizedBox(width: width, child: child),
    );
  }
}

/// 남은 칸에 글을 채워요. 큰 글씨 설정에서 칸이 모자라면 끝이 잘리지 않게 통째로 줄여요.
class FitParagraph extends StatelessWidget {
  const FitParagraph(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => ScaleDownBox(
        width: box.maxWidth,
        alignment: Alignment.topLeft,
        child: Text(text, style: style),
      ),
    );
  }
}
