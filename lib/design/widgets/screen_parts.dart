import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import '../typography.dart';
import 'square_tile.dart';

/// 탭 화면 맨 위 제목. 오른쪽에 짧은 값(예: 오늘 누적)을 붙일 수 있어요.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // 높이는 32 이상으로 두고, 큰 글씨에서는 제목 아래가 잘리지 않게 늘어나요.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: AppType.text(22, weight: FontWeight.w800)),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// 타일 묶음 위의 작은 이름(예: "내 평소 · 최근 4주").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.action});
  final String text;

  /// 이름 오른쪽 끝의 작은 버튼(예: [SectionAction] "＋ 추가"). 묶음 안 타일 수와 상관없이 늘 같은 자리예요.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: AppType.text(13, weight: FontWeight.w700, color: AppColors.inkMuted),
    );
    final a = action;
    if (a == null) {
      return Padding(
        padding: const EdgeInsets.only(top: AppSpace.section + 4, bottom: 8),
        child: label,
      );
    }
    // 버튼은 누르는 곳이 44 높이라서, 위아래 여백을 덜어 이름 글자 위치를 다른 묶음과 맞춰요.
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.section + 4 - 14),
      child: Row(
        children: [
          Expanded(child: label),
          a,
        ],
      ),
    );
  }
}

/// 묶음 이름 옆의 작은 버튼. 보이는 알약은 낮지만 누르는 곳은 44 높이예요.
class SectionAction extends StatelessWidget {
  const SectionAction({
    super.key,
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Center(
            widthFactor: 1,
            child: Material(
              color: AppColors.tile,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 18, color: AppColors.ink),
                      const SizedBox(width: 4),
                      Text(label, style: AppType.text(13, weight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 타일 한 줄. [fill]칸보다 타일이 적으면 [slot] 폭의 빈 칸으로 채워 왼쪽부터 놓여요.
class TileRow extends StatelessWidget {
  const TileRow({super.key, required this.children, this.fill, this.slot = 0});
  final List<Widget> children;
  final int? fill;
  final double slot;

  @override
  Widget build(BuildContext context) {
    final f = fill;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ...children,
        if (f != null)
          for (var i = children.length; i < f; i++) SizedBox(width: slot),
      ],
    );
  }
}

/// 타일을 [perRow]개씩 줄 바꿈해서 쌓아요.
class TileWrap extends StatelessWidget {
  const TileWrap({super.key, required this.children, required this.perRow, required this.slot});
  final List<Widget> children;
  final int perRow;
  final double slot;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < children.length; i += perRow) ...[
          if (i > 0) const SizedBox(height: AppSpace.gap),
          TileRow(fill: perRow, slot: slot, children: children.sublist(i, (i + perRow).clamp(0, children.length))),
        ],
      ],
    );
  }
}

/// 글이 들어가는 큰 타일(안내, 설명). 아이콘, 굵은 제목, 짧은 본문.
class NoteTile extends StatelessWidget {
  const NoteTile({
    super.key,
    required this.size,
    required this.icon,
    required this.title,
    required this.body,
    this.onTap,
    this.alert = false,
  });

  final double size;
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onTap;

  /// 놓치면 안 되는 안내. 아이콘을 빨간색으로 칠해요.
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: Semantics(
        container: true,
        button: onTap != null,
        label: '$title. $body',
        excludeSemantics: true,
        // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
        onTap: onTap,
        child: Material(
          color: AppColors.tile,
          borderRadius: BorderRadius.circular(AppRadius.bigTile),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.bigTilePadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 20, color: alert ? AppColors.alert : AppColors.ink),
                      const Spacer(),
                      if (onTap != null) const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.inkMuted),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(title, style: AppType.text(14, weight: FontWeight.w800), maxLines: 2),
                  const SizedBox(height: 4),
                  Expanded(
                    child: FitParagraph(body, style: AppType.text(12, color: AppColors.inkMuted).copyWith(height: 1.4)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
