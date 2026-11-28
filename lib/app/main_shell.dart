import 'package:material_ui/material_ui.dart';

import '../features/calendar/calendar_screen.dart';
import '../features/goal/goal_screen.dart';
import '../features/health/health_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/widgets/app_tab_bar.dart';
import '../features/timer/timer_screen.dart';
import 'home_controller.dart';

/// 아래 탭 5개(홈, 캘린더, 타이머, 건강, 목표)를 오가요. 홈이 아닌 탭에서 뒤로 가기를 누르면 홈으로 와요.
class MainShell extends StatefulWidget {
  const MainShell({super.key, required this.controller, this.onOpenChanges});

  final HomeController controller;
  final VoidCallback? onOpenChanges;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  AppTab _tab = AppTab.home;

  void _go(AppTab tab) {
    if (tab != _tab) setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final data = c.data;
    final bar = AppTabBar(
      current: _tab,
      onSelect: _go,
      badges: {if (data.changeCount > 0 || data.remindersOff) AppTab.calendar, if (data.goalNudge != null) AppTab.goal},
    );
    final screen = switch (_tab) {
      AppTab.home => HomeScreen(
        data: data,
        controller: c,
        onOpenChanges: widget.onOpenChanges,
        onOpenTimer: () => _go(AppTab.timer),
        onOpenHealth: () => _go(AppTab.health),
        tabBar: bar,
      ),
      AppTab.calendar => CalendarScreen(controller: c, tabBar: bar, onOpenChanges: widget.onOpenChanges),
      AppTab.timer => TimerScreen(controller: c, tabBar: bar),
      AppTab.health => HealthScreen(controller: c, tabBar: bar),
      AppTab.goal => GoalScreen(controller: c, tabBar: bar),
    };
    return PopScope(
      canPop: _tab == AppTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(AppTab.home);
      },
      child: screen,
    );
  }
}
