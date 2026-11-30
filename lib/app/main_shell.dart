import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';
import '../features/calendar/calendar_screen.dart';
import '../features/goal/goal_screen.dart';
import '../features/health/health_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/widgets/app_tab_bar.dart';
import '../features/timer/timer_screen.dart';
import 'home_controller.dart';

/// 아래 탭 5개(홈, 캘린더, 타이머, 건강, 목표)를 오가요. 홈이 아닌 탭에서 뒤로 가기를 누르면 홈으로 와요.
///
/// 탭 화면은 가로로 이어진 페이지라 손가락을 따라 좌우로 넘어가고, 한 번 연 탭은 상태(스크롤, 고른 것)를 지켜요.
/// 아래 유리 탭 바의 캡슐은 페이지 위치를 실시간으로 따라가요.
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.controller, this.onOpenChanges});

  final HomeController controller;
  final VoidCallback? onOpenChanges;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  AppTab _tab = AppTab.home;
  final _pages = PageController();

  /// 탭을 눌러 페이지가 움직이는 중이면 true(중간 페이지를 지날 때 탭이 바뀐 것으로 보지 않게).
  bool _programmatic = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  double get _page => _pages.hasClients && _pages.position.haveDimensions
      ? (_pages.page ?? _tab.index.toDouble())
      : _tab.index.toDouble();

  /// [tab]으로 가요. 멀리 갈수록 조금 더 길게, 감속 곡선으로 미끄러져요.
  void _go(AppTab tab) {
    if (tab != _tab) {
      HapticFeedback.selectionClick();
      setState(() => _tab = tab);
    }
    if (!_pages.hasClients) return;
    final distance = (_page - tab.index).abs();
    if (distance < 0.001) return;
    final d = Motion.of(context, Duration(milliseconds: (300 + 90 * distance).round().clamp(300, 620)));
    if (d == Duration.zero) {
      _pages.jumpToPage(tab.index);
      return;
    }
    _programmatic = true;
    _pages.animateToPage(tab.index, duration: d, curve: Motion.emphasized).whenComplete(() => _programmatic = false);
  }

  void _onPageChanged(int i) {
    if (_programmatic || i == _tab.index) return;
    HapticFeedback.selectionClick();
    setState(() => _tab = AppTab.values[i]);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final data = c.data;
    final screens = <Widget>[
      HomeScreen(
        data: data,
        controller: c,
        onOpenChanges: widget.onOpenChanges,
        onOpenTimer: () => _go(AppTab.timer),
        onOpenHealth: () => _go(AppTab.health),
      ),
      CalendarScreen(controller: c, onOpenChanges: widget.onOpenChanges),
      TimerScreen(controller: c),
      HealthScreen(controller: c),
      GoalScreen(controller: c),
    ];
    return PopScope(
      canPop: _tab == AppTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(AppTab.home);
      },
      // 시트가 올라오면 이 화면 전체가 살짝 뒤로 물러나요(iOS 페이지 시트처럼, 두 OS 모두).
      child: SheetDepthEffect(
        // 본문이 떠 있는 탭 바 뒤까지 이어져서, 유리 너머로 흐리게 비쳐요.
        // Scaffold.extendBody 대신 직접 겹쳐요. extendBody는 본문을 LayoutBuilder로 감싸서, 본문 안의 움직이는
        // 위젯(굴러가는 시계 숫자 등)이 바뀔 때마다 화면 틀 전체를 다시 배치하고 페이지를 다시 그리게 돼요.
        child: Scaffold(
          body: Stack(
            children: [
              _BarInset(
                child: PageView(
                  controller: _pages,
                  onPageChanged: _onPageChanged,
                  children: [
                    for (final tab in AppTab.values)
                      // 보이지 않는 탭의 애니메이션은 멈춰서 배터리를 아껴요.
                      _KeepAlivePage(active: tab == _tab, child: screens[tab.index]),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AppTabBar(
                  current: _tab,
                  onSelect: _go,
                  pages: _pages,
                  badges: {
                    if (data.changeCount > 0 || data.remindersOff) AppTab.calendar,
                    if (data.goalNudge != null) AppTab.goal,
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 한 번 열린 탭은 화면 밖으로 넘겨도 상태를 지켜요.
class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TickerMode(
      enabled: widget.active,
      child: RepaintBoundary(child: widget.child),
    );
  }
}

/// 페이지에 "아래쪽은 이만큼 떠 있는 탭 바가 가려요"라고 알려 줘요(MediaQuery.padding.bottom).
/// 가리는 높이: 막대 + 아래 여백(기기 안전 영역, 최소 8).
///
/// 화면 정보(MediaQuery)는 이 위젯만 읽어요. 탭 껍데기가 직접 읽으면 키보드가 올라오는 동안 매 프레임
/// 껍데기와 다섯 탭 화면을 전부 다시 만들게 돼요. 여기서는 [child]를 그대로 넘겨서 탭 화면은 그대로예요.
class _BarInset extends StatelessWidget {
  const _BarInset({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final inset = AppTabBar.height + math.max(8.0, mq.padding.bottom);
    return MediaQuery(
      data: mq.copyWith(padding: mq.padding.copyWith(bottom: inset)),
      child: child,
    );
  }
}
