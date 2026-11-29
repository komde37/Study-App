import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_database.dart';
import '../data/health_controller.dart';
import '../data/health_gateway.dart';
import '../data/planner_controller.dart';
import '../design/tokens.dart';
import '../domain/models.dart';
import '../features/goal/goal_screen.dart';
import '../features/health/health_screen.dart';
import '../features/home/home_screen.dart';
import '../features/timer/timer_screen.dart';

class SuheomPlannerApp extends StatefulWidget {
  const SuheomPlannerApp({super.key, this.database, this.now, this.healthGateway});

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

  void open(int i) => setState(() => index = i);

  void startTask(StudyTask task) {
    timerLaunch.value = task;
    open(AppTab.timer);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Scaffold(
      body: IndexedStack(
        index: index,
        children: [
          HomeScreen(controller: c, health: widget.health, onOpenTab: open, onStartTask: startTask),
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
            height: 56,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  IconButton(
                    tooltip: _tabs[i].$1,
                    isSelected: i == index,
                    onPressed: () => open(i),
                    icon: Icon(_tabs[i].$2, color: AppColors.faint),
                    selectedIcon: Icon(_tabs[i].$3, color: AppColors.strong),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.title, required this.description, required this.onBack});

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
            Text(description, style: AppText.body(size: 14, color: AppColors.subText, height: 1.5)),
            const SizedBox(height: 4),
            Text('다음 단계에서 만들어요.', style: AppText.body(size: 14, color: AppColors.subText)),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onBack,
              style: FilledButton.styleFrom(backgroundColor: AppColors.strong, minimumSize: const Size(120, 48)),
              child: Text('홈으로', style: AppText.body(size: 14, weight: FontWeight.w700, color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
