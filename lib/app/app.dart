import 'dart:math' as math;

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
      // 끝에서 고무줄처럼 늘어나는 iOS 스크롤.
      scrollBehavior: const IosScrollBehavior(),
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

  /// 탭 화면들을 가로로 넘기는 페이지(ZEN.COM처럼 손가락을 따라 넘어가요).
  late final PageController pages = PageController();

  /// 탭을 눌러 페이지가 움직이는 중이면 true(중간 페이지를 지날 때 탭이 바뀐 것으로 보지 않게).
  bool programmatic = false;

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
    pages.dispose();
    timerLaunch.dispose();
    super.dispose();
  }

  double get page => pages.hasClients && pages.position.haveDimensions
      ? (pages.page ?? index.toDouble())
      : index.toDouble();

  /// [i]번 탭으로 가요. 멀리 갈수록 조금 더 길게, 감속 곡선으로 미끄러져요.
  void open(int i) {
    if (i != index) {
      HapticFeedback.selectionClick();
      setState(() => index = i);
    }
    if (!pages.hasClients) return;
    final distance = (page - i).abs();
    if (distance < 0.001) return;
    final d = Motion.of(
      context,
      Duration(milliseconds: (300 + 90 * distance).round().clamp(300, 620)),
    );
    if (d == Duration.zero) {
      pages.jumpToPage(i);
      return;
    }
    programmatic = true;
    pages
        .animateToPage(i, duration: d, curve: Motion.emphasized)
        .whenComplete(() => programmatic = false);
  }

  void onPageChanged(int i) {
    if (programmatic || i == index) return;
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
    final screens = <Widget>[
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
    ];
    // 시트가 올라오면 이 화면 전체가 살짝 뒤로 물러나요(iOS 페이지 시트).
    return SheetDepthEffect(
      child: Scaffold(
        // 본문이 떠 있는 탭바 뒤까지 이어져서, 유리 너머로 흐리게 비쳐요.
        extendBody: true,
        body: PageView(
          controller: pages,
          onPageChanged: onPageChanged,
          children: [
            for (var i = 0; i < screens.length; i++)
              _KeepAlivePage(
                // 보이지 않는 탭의 애니메이션은 멈춰서 배터리를 아껴요.
                active: i == index,
                child: screens[i],
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: SizedBox(
              height: 64,
              child: _GlassTabBar(
                tabs: _tabs,
                index: index,
                pages: pages,
                onSelect: open,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 한 번 열린 탭은 화면 밖으로 넘겨도 상태(스크롤, 타이머)를 그대로 지켜요.
class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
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

/// 떠 있는 틴트 유리 탭바. 진한 틴트 캡슐이 페이지 위치를 실시간으로 따라가요.
/// 두 칸 사이를 지날 때 가장 많이 늘어났다가(액체처럼) 칸에 맞으면 제 모양으로 돌아와요.
/// 지나가는 아이콘은 하얗게 바뀌고, 막대 위를 좌우로 끌면 페이지도 함께 넘어가요.
class _GlassTabBar extends StatefulWidget {
  const _GlassTabBar({
    required this.tabs,
    required this.index,
    required this.pages,
    required this.onSelect,
  });

  final List<(String, IconData, IconData)> tabs;
  final int index;
  final PageController pages;
  final ValueChanged<int> onSelect;

  @override
  State<_GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<_GlassTabBar> {
  bool dragging = false;
  int lastSlot = 0;

  int get n => widget.tabs.length;

  double get page =>
      widget.pages.hasClients && widget.pages.position.haveDimensions
      ? (widget.pages.page ?? widget.index.toDouble())
      : widget.index.toDouble();

  void _dragStart(DragStartDetails d) {
    if (!widget.pages.hasClients) return;
    setState(() => dragging = true);
    lastSlot = page.round();
  }

  void _dragUpdate(DragUpdateDetails d, double slot) {
    if (!widget.pages.hasClients) return;
    final pos = widget.pages.position;
    final next = (page + d.delta.dx / slot).clamp(0.0, n - 1.0);
    pos.jumpTo(next * pos.viewportDimension);
    final s = next.round();
    if (s != lastSlot) {
      lastSlot = s;
      HapticFeedback.selectionClick();
    }
  }

  void _dragEnd(DragEndDetails d, double slot) {
    setState(() => dragging = false);
    final v = d.velocity.pixelsPerSecond.dx / slot;
    // 손을 뗀 속도도 반영해서 가까운 칸에 착 붙어요.
    widget.onSelect((page + v * 0.08).round().clamp(0, n - 1));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final slot = c.maxWidth / n;
        final lensW = (slot - 8).clamp(40.0, 64.0);
        const lensH = 48.0;
        return GestureDetector(
          onHorizontalDragStart: _dragStart,
          onHorizontalDragUpdate: (d) => _dragUpdate(d, slot),
          onHorizontalDragEnd: (d) => _dragEnd(d, slot),
          child: DecoratedBox(
            decoration: const ShapeDecoration(
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.all(Radius.circular(32)),
              ),
              shadows: [
                BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: GlassPanel(
              radius: 32,
              child: AnimatedBuilder(
                animation: widget.pages,
                builder: (context, _) {
                  final pos = page;
                  final frac = pos - pos.floorToDouble();
                  final stretch =
                      0.38 * math.sin(math.pi * frac) + (dragging ? 0.08 : 0);
                  final w = lensW * (1 + stretch);
                  final h = lensH * (1 - stretch * 0.22);
                  return Stack(
                    children: [
                      Positioned(
                        left: pos * slot + (slot - w) / 2,
                        top: (c.maxHeight - h) / 2,
                        width: w,
                        height: h,
                        child: const DecoratedBox(
                          decoration: ShapeDecoration(
                            color: Glass.deepTint,
                            shape: StadiumBorder(),
                            shadows: [
                              BoxShadow(
                                color: Color(0x33000000),
                                blurRadius: 10,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < n; i++)
                            SizedBox(
                              width: slot,
                              height: c.maxHeight,
                              child: _GlassTab(
                                label: widget.tabs[i].$1,
                                icon: widget.tabs[i].$2,
                                selectedIcon: widget.tabs[i].$3,
                                selected: i == widget.index,
                                // 캡슐이 이 칸에 얼마나 겹쳐 있는지(0~1).
                                cover: (1 - (pos - i).abs()).clamp(0.0, 1.0),
                                onTap: () => widget.onSelect(i),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GlassTab extends StatelessWidget {
  const _GlassTab({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.cover,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final double cover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(AppColors.subText, Colors.white, cover)!;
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
          highlightColor: const Color(0x00000000),
          splashColor: const Color(0x00000000),
          child: Center(
            child: Transform.scale(
              scale: 1 + 0.08 * cover,
              child: Icon(
                cover > 0.5 ? selectedIcon : icon,
                size: 24,
                color: color,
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
