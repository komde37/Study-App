import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_database.dart';
import '../data/health_controller.dart';
import '../data/health_gateway.dart';
import '../data/planner_controller.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../domain/models.dart';
import '../features/goal/goal_screen.dart';
import '../features/health/health_screen.dart';
import '../features/home/home_screen.dart';
import '../features/timer/timer_screen.dart';

class SuheomPlannerApp extends StatefulWidget {
  const SuheomPlannerApp({
    super.key,
    this.database,
    this.now,
    this.healthGateway,
  });

  /// 테스트에서 메모리 DB를 넘길 때만 써요. 없으면 기기 안 SQLite 파일.
  final AppDatabase? database;

  /// 테스트에서 시각을 고정할 때만 넘겨요.
  final DateTime? now;

  /// 테스트에서 가짜 건강앱을 넘길 때만 써요. 없으면 기기의 Health Connect / HealthKit.
  final HealthGateway? healthGateway;

  @override
  State<SuheomPlannerApp> createState() => _SuheomPlannerAppState();
}

class _SuheomPlannerAppState extends State<SuheomPlannerApp> {
  late final AppDatabase db = widget.database ?? AppDatabase();
  late final PlannerController controller = PlannerController(
    db,
    clock: widget.now == null ? null : () => widget.now!,
  );
  late final HealthController health = HealthController(
    gateway: widget.healthGateway ?? DeviceHealthGateway(),
    db: db,
    clock: widget.now == null ? null : () => widget.now!,
  );

  @override
  void initState() {
    super.initState();
    controller.load().then((_) => health.init());
  }

  @override
  void dispose() {
    controller.dispose();
    health.dispose();
    if (widget.database == null) db.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.accentBlue,
        surface: AppColors.background,
      ),
    );
    return MaterialApp(
      title: '수험 플래너',
      debugShowCheckedModeBanner: false,
      // 날짜·시간 선택 창, 버튼 툴팁 같은 기본 문구를 한국어로.
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: base.copyWith(
        textTheme: AppText.useGoogleFonts
            ? GoogleFonts.notoSansKrTextTheme(base.textTheme)
            : base.textTheme.apply(fontFamily: AppText.localBodyFamily),
        // 알림 막대는 떠 있는 둥근 모양으로, 아래에서 미끄러져 올라와요.
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.strong,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
          ),
        ),
      ),
      home: AppShell(controller: controller, health: health),
    );
  }
}

/// 하단 탭 5개(홈, 캘린더, 타이머, 건강, 목표).
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller, required this.health});

  final PlannerController controller;
  final HealthController health;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int index = AppTab.home;

  /// 홈의 "지금 할 일"을 타이머로 넘길 때 써요.
  final timerLaunch = ValueNotifier<StudyTask?>(null);

  static const _tabs = <(String, IconData, IconData)>[
    ('홈', Icons.home_outlined, Icons.home_rounded),
    ('캘린더', Icons.calendar_today_outlined, Icons.calendar_today),
    ('타이머', Icons.timer_outlined, Icons.timer),
    ('건강', Icons.monitor_heart_outlined, Icons.monitor_heart),
    ('목표', Icons.flag_outlined, Icons.flag),
  ];

  @override
  void dispose() {
    timerLaunch.dispose();
    super.dispose();
  }

  void open(int i) {
    if (i == index) return;
    HapticFeedback.selectionClick();
    setState(() => index = i);
  }

  void startTask(StudyTask task) {
    timerLaunch.value = task;
    open(AppTab.timer);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      body: FadeThroughStack(
        index: index,
        children: [
          HomeScreen(
            controller: c,
            health: widget.health,
            onOpenTab: open,
            onStartTask: startTask,
          ),
          _ComingSoon(
            title: '캘린더',
            description: '폰 캘린더 일정을 읽고, 일정이 바뀌면 연결된 할 일과 알림을 다시 잡아요.',
            onBack: () => open(AppTab.home),
          ),
          TimerScreen(controller: c, launch: timerLaunch),
          HealthScreen(health: widget.health),
          GoalScreen(controller: c),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.background,
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: _NavBar(tabs: _tabs, index: index, onTap: open),
          ),
        ),
      ),
    );
  }
}

/// 탭 전환: 머티리얼 "페이드 스루". 나가는 화면이 먼저 빠르게 사라지고,
/// 들어오는 화면이 살짝 작은 크기에서 커지며 나타나요. 모든 탭의 상태(스크롤, 타이머)는 유지돼요.
class FadeThroughStack extends StatefulWidget {
  const FadeThroughStack({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  State<FadeThroughStack> createState() => _FadeThroughStackState();
}

class _FadeThroughStackState extends State<FadeThroughStack>
    with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(
    vsync: this,
    duration: Motion.medium,
    value: 1,
  );
  late int current = widget.index;
  int? previous;

  late final Animation<double> outOpacity = Tween(begin: 1.0, end: 0.0).animate(
    CurvedAnimation(
      parent: c,
      curve: const Interval(0, 0.35, curve: Curves.easeIn),
    ),
  );
  late final Animation<double> inOpacity = CurvedAnimation(
    parent: c,
    curve: const Interval(0.3, 1, curve: Curves.easeOut),
  );
  late final Animation<double> inScale = Tween(begin: 0.94, end: 1.0).animate(
    CurvedAnimation(
      parent: c,
      curve: const Interval(0.3, 1, curve: Motion.emphasized),
    ),
  );

  @override
  void initState() {
    super.initState();
    c.addStatusListener((status) {
      if (status == AnimationStatus.completed && previous != null) {
        setState(() => previous = null);
      }
    });
  }

  @override
  void didUpdateWidget(FadeThroughStack old) {
    super.didUpdateWidget(old);
    if (widget.index != current) {
      previous = current;
      current = widget.index;
      c.duration = Motion.of(context, const Duration(milliseconds: 380));
      c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [for (var i = 0; i < widget.children.length; i++) _slot(i)],
    );
  }

  Widget _slot(int i) {
    final isCurrent = i == current;
    final isLeaving = i == previous;
    final visible = isCurrent || isLeaving;
    // 모든 탭이 같은 구조를 유지해야 상태가 보존돼요.
    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: visible,
        child: IgnorePointer(
          ignoring: !isCurrent,
          child: FadeTransition(
            opacity: isCurrent
                ? inOpacity
                : (isLeaving ? outOpacity : kAlwaysCompleteAnimation),
            child: ScaleTransition(
              scale: isCurrent ? inScale : kAlwaysCompleteAnimation,
              child: RepaintBoundary(child: widget.children[i]),
            ),
          ),
        ),
      ),
    );
  }
}

/// 하단 탭바: 선택 표시가 미끄러지듯 따라가고, 고른 아이콘은 튀어 오르며 채워져요.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.tabs, required this.index, required this.onTap});

  final List<(String, IconData, IconData)> tabs;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth / tabs.length;
        const pillW = 56.0;
        const pillH = 36.0;
        return Stack(
          children: [
            AnimatedPositioned(
              duration: Motion.of(context, const Duration(milliseconds: 420)),
              curve: Motion.emphasized,
              left: index * w + (w - pillW) / 2,
              top: (c.maxHeight - pillH) / 2,
              width: pillW,
              height: pillH,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFFF0F0F2),
                  borderRadius: BorderRadius.all(Radius.circular(18)),
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < tabs.length; i++)
                  SizedBox(
                    width: w,
                    height: c.maxHeight,
                    child: _NavButton(
                      label: tabs[i].$1,
                      icon: tabs[i].$2,
                      selectedIcon: tabs[i].$3,
                      selected: i == index,
                      onTap: () => onTap(i),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 30,
          child: Center(
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.medium),
              switchInCurve: Motion.springy,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween(begin: 0.6, end: 1.0).animate(animation),
                  child: child,
                ),
              ),
              child: Icon(
                selected ? selectedIcon : icon,
                key: ValueKey(selected),
                size: 24,
                color: selected ? AppColors.strong : AppColors.faint,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({
    required this.title,
    required this.description,
    required this.onBack,
  });

  final String title;
  final String description;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.body(size: 22, weight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
              description,
              style: AppText.body(
                size: 14,
                color: AppColors.subText,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '다음 단계에서 만들어요.',
              style: AppText.body(size: 14, color: AppColors.subText),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onBack,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.strong,
                minimumSize: const Size(120, 48),
              ),
              child: Text(
                '홈으로',
                style: AppText.body(
                  size: 14,
                  weight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
