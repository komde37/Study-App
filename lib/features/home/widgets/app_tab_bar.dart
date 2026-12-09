import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/motion.dart';
import '../../../design/tokens.dart';

enum AppTab {
  home('홈', Icons.home_outlined, Icons.home),
  calendar('캘린더', Icons.calendar_today_outlined, Icons.calendar_today),
  timer('타이머', Icons.timer_outlined, Icons.timer),
  health('건강', Icons.monitor_heart_outlined, Icons.monitor_heart),
  goal('설정', Icons.settings_outlined, Icons.settings);

  const AppTab(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// 아래 탭 바: 화면 위에 떠 있는 진한 틴트 유리 막대. 아이콘만 보이고 이름은 화면 읽기와 길게 누르기로 알려 줘요.
///
/// [pages]가 있으면 진한 캡슐이 페이지 위치를 실시간으로 따라가요. 두 칸 사이를 지날 때 가장 많이 늘어났다가
/// 칸에 맞으면 제 모양으로 돌아오고, 지나가는 아이콘은 하얗게 바뀌어요. 막대를 좌우로 끌면 페이지도 함께 넘어가요.
class AppTabBar extends StatefulWidget {
  const AppTabBar({super.key, required this.current, this.onSelect, this.badges = const {}, this.pages});

  final AppTab current;
  final ValueChanged<AppTab>? onSelect;

  /// 빨간 점을 붙일 탭(답하지 않은 집중 목표 제안, 바뀐 일정).
  final Set<AppTab> badges;

  /// 탭 화면들을 넘기는 페이지. 없으면 캡슐이 [current]에 머물러요(시안 비교용).
  final PageController? pages;

  /// 막대 높이(떠 있는 여백 제외).
  static const height = 64.0;

  @override
  State<AppTabBar> createState() => _AppTabBarState();
}

class _AppTabBarState extends State<AppTabBar> {
  bool _dragging = false;
  int _lastSlot = 0;

  int get _n => AppTab.values.length;

  double get _page {
    final p = widget.pages;
    if (p != null && p.hasClients && p.position.haveDimensions) return p.page ?? widget.current.index.toDouble();
    return widget.current.index.toDouble();
  }

  bool get _canDrag => widget.pages != null && widget.onSelect != null;

  void _dragStart(DragStartDetails d) {
    if (!(widget.pages?.hasClients ?? false)) return;
    setState(() => _dragging = true);
    _lastSlot = _page.round();
  }

  void _dragUpdate(DragUpdateDetails d, double slot) {
    final pages = widget.pages;
    if (pages == null || !pages.hasClients) return;
    final pos = pages.position;
    final next = (_page + d.delta.dx / slot).clamp(0.0, _n - 1.0);
    pos.jumpTo(next * pos.viewportDimension);
    final s = next.round();
    if (s != _lastSlot) {
      _lastSlot = s;
      HapticFeedback.selectionClick();
    }
  }

  void _dragEnd(DragEndDetails d, double slot) {
    setState(() => _dragging = false);
    final v = d.velocity.pixelsPerSecond.dx / slot;
    // 손을 뗀 속도도 반영해서 가까운 칸에 착 붙어요.
    widget.onSelect?.call(AppTab.values[(_page + v * 0.08).round().clamp(0, _n - 1)]);
  }

  @override
  Widget build(BuildContext context) {
    // 막대 폭은 화면 폭에서 바로 구해요(LayoutBuilder 안에서 캡슐·아이콘이 움직이면 막대 전체를 매 프레임 다시 그려요).
    // 탭 바는 늘 화면 폭 전체에 놓여요.
    final pad = MediaQuery.paddingOf(context);
    final innerWidth = MediaQuery.sizeOf(context).width - pad.left - pad.right - AppSpace.screenX * 2;
    const barHeight = AppTabBar.height;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.screenX),
        child: SizedBox(
          height: AppTabBar.height,
          child: Builder(
            builder: (context) {
              final slot = innerWidth / _n;
              final lensW = (slot - 8).clamp(40.0, 64.0);
              const lensH = 48.0;
              final Listenable pages = widget.pages ?? const AlwaysStoppedAnimation<double>(0);
              final bar = DecoratedBox(
                decoration: const ShapeDecoration(
                  shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.all(Radius.circular(32))),
                  shadows: [BoxShadow(color: Color(0x1F000000), blurRadius: 24, offset: Offset(0, 8))],
                ),
                child: GlassPanel(
                  radius: 32,
                  // 넘기는 동안 바뀌는 건 캡슐 위치와 아이콘 색뿐이라, 그 둘만 따로 다시 그려요.
                  // (막대 전체를 매 프레임 다시 만들면 버튼마다 감싼 부분까지 다시 그려서 넘김이 무거워져요.)
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: AnimatedBuilder(
                            animation: pages,
                            builder: (context, _) {
                              final pos = _page;
                              final frac = pos - pos.floorToDouble();
                              final stretch = 0.38 * math.sin(math.pi * frac) + (_dragging ? 0.08 : 0);
                              final w = lensW * (1 + stretch);
                              final h = lensH * (1 - stretch * 0.22);
                              return Stack(
                                children: [
                                  Positioned(
                                    left: pos * slot + (slot - w) / 2,
                                    top: (barHeight - h) / 2,
                                    width: w,
                                    height: h,
                                    child: const DecoratedBox(
                                      decoration: ShapeDecoration(
                                        color: Glass.deepTint,
                                        shape: StadiumBorder(),
                                        shadows: [
                                          BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 3)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final tab in AppTab.values)
                            SizedBox(
                              width: slot,
                              height: barHeight,
                              child: _TabButton(
                                tab: tab,
                                selected: tab == widget.current,
                                badge: widget.badges.contains(tab),
                                pages: pages,
                                // 캡슐이 이 칸에 얼마나 겹쳐 있는지(0~1).
                                cover: () => (1 - (_page - tab.index).abs()).clamp(0.0, 1.0),
                                onTap: widget.onSelect == null ? null : () => widget.onSelect!(tab),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
              if (!_canDrag) return bar;
              return GestureDetector(
                onHorizontalDragStart: _dragStart,
                onHorizontalDragUpdate: (d) => _dragUpdate(d, slot),
                onHorizontalDragEnd: (d) => _dragEnd(d, slot),
                child: bar,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.selected,
    required this.badge,
    required this.pages,
    required this.cover,
    required this.onTap,
  });

  final AppTab tab;
  final bool selected;
  final bool badge;

  /// 페이지가 움직일 때 아이콘만 다시 그리려고 들어요.
  final Listenable pages;

  /// 지금 캡슐이 이 칸에 얼마나 겹쳐 있는지(0~1).
  final double Function() cover;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tab.label,
      child: Semantics(
        button: true,
        selected: selected,
        enabled: onTap != null,
        label: tab.label,
        hint: badge ? '확인할 것이 있어요' : null,
        excludeSemantics: true,
        // 화면 읽기 프로그램(TalkBack·VoiceOver)으로도 누를 수 있게 동작을 붙여요.
        onTap: onTap,
        child: InkResponse(
          onTap: onTap,
          radius: 30,
          highlightColor: const Color(0x00000000),
          splashColor: const Color(0x00000000),
          child: Center(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: pages,
                builder: (context, _) {
                  final k = cover();
                  final color = Color.lerp(AppColors.inkMuted, AppColors.onStrong, k)!;
                  return Transform.scale(
                    scale: 1 + 0.08 * k,
                    child: Badge(
                      isLabelVisible: badge,
                      smallSize: 8,
                      backgroundColor: AppColors.alert,
                      child: Icon(k > 0.5 ? tab.selectedIcon : tab.icon, size: 24, color: color),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
