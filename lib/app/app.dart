import 'package:flutter/services.dart' show SystemNavigator, SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../domain/schedule_changes.dart';
import '../features/calendar/schedule_change_screen.dart';
import '../features/health/privacy_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/home_state.dart';
import '../features/home/widgets/app_tab_bar.dart';
import '../features/setup/setup_screen.dart';
import '../features/timer/long_timer_sheet.dart';
import 'home_controller.dart';
import 'launch_intent.dart';
import 'main_shell.dart';

/// 시스템 글씨 크기를 따라가는 최대 배율.
const maxTextScale = 1.3;

/// 이보다 좁은 화면(1세대 iPhone SE 같은 320폭)은 [layoutWidth] 폭으로 그린 뒤 비율대로 줄여 보여 줘요.
/// 한 줄에 네 개씩 놓는 작은 타일이 320폭에서는 한 변 61픽셀이라 글이 들어가지 않기 때문이에요(iPhone의 "확대된 디스플레이"와 같은 방식).
const narrowScreenWidth = 340.0;
const layoutWidth = 360.0;

/// 흰 바탕이라 위 상태 표시줄과 아래 탐색 막대의 아이콘을 검게 그려요.
/// 앱 바가 없어서 따로 정하지 않으면 흰 아이콘이 흰 바탕에 묻힐 수 있어요(안드로이드 15부터 화면 끝까지 그려요).
const _systemBars = SystemUiOverlayStyle(
  statusBarColor: Color(0x00000000),
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: AppColors.background,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarDividerColor: Color(0x00000000),
);

class StudyPlannerApp extends StatelessWidget {
  const StudyPlannerApp({super.key, this.home, this.controller});

  /// 고정된 홈 데이터(테스트, 시안 비교 스크린샷). [controller]가 없을 때 써요.
  final HomeViewData? home;

  /// 실제 앱. 데이터베이스와 건강앱에서 읽고, 앱으로 돌아올 때마다 새로 읽어요.
  final HomeController? controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return MaterialApp(
      title: '수험 플래너',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // 스크롤 끝 처리는 OS를 따라가요(iOS 고무줄, 안드로이드 늘어남).
      scrollBehavior: const AppScrollBehavior(),
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // 타일은 정사각형 고정이라 아주 큰 글씨에서는 넘쳐요. 시스템 글씨 크기는 1.3배까지만 따라가요.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: _systemBars,
        // 화면을 만지면 장식 움직임이 깨어나고, 한동안 손대지 않으면 쉬어요(배터리).
        child: AmbientScope(
          child: _FitNarrowScreen(
            child: MediaQuery.withClampedTextScaling(maxScaleFactor: maxTextScale, child: child!),
          ),
        ),
      ),
      home: c != null
          ? _LiveHome(controller: c)
          : HomeScreen(
              data: home ?? HomeViewData.sample(),
              tabBar: const AppTabBar(current: AppTab.home),
            ),
    );
  }
}

class _LiveHome extends StatefulWidget {
  const _LiveHome({required this.controller});
  final HomeController controller;

  @override
  State<_LiveHome> createState() => _LiveHomeState();
}

class _LiveHomeState extends State<_LiveHome> {
  late final AppLifecycleListener _lifecycle;

  /// 이미 띄운 변경 묶음. "나중에"를 눌렀으면 같은 변경으로 다시 띄우지 않아요(머리 알약으로는 열 수 있어요).
  String? _shownChanges;
  bool _showingChanges = false;

  @override
  void initState() {
    super.initState();
    // Health Connect 설치나 권한 화면에서 돌아오면 다시 확인해요. 날짜가 바뀌었어도, 캘린더가 바뀌었어도 새로 읽어요.
    final c = widget.controller;
    _lifecycle = AppLifecycleListener(
      onResume: c.refresh,
      onShow: () => c.setOnScreen(true),
      onHide: () => c.setOnScreen(false),
    );
    c.setOnScreen(true);
    widget.controller
      ..addListener(_maybeShowChanges)
      ..addListener(_maybeAskLongTimer);
    // 화면을 만들기 전에 이미 읽어 둔 변경이 있을 수 있어요.
    _maybeShowChanges();
    _maybeAskLongTimer();
    // Health Connect 권한 화면의 "개인정보 처리방침"으로 열리면 안내를 바로 보여 줘요.
    // 그렇게 처음 열렸으면 안내를 닫을 때 앱도 닫아서 Health Connect(또는 설정)로 돌아가요.
    LaunchIntent.initial().then((action) => _onLaunch(action, leaveAfter: true));
    LaunchIntent.listen(_onLaunch);
  }

  @override
  void dispose() {
    LaunchIntent.listen(null);
    widget.controller
      ..removeListener(_maybeShowChanges)
      ..removeListener(_maybeAskLongTimer);
    widget.controller.setOnScreen(false);
    _lifecycle.dispose();
    super.dispose();
  }

  bool _showingPrivacy = false;

  /// 채널 응답이나 다시 열림 알림에서 불려요(그리는 중이 아니라서 바로 띄워도 돼요).
  Future<void> _onLaunch(String? action, {bool leaveAfter = false}) async {
    if (!mounted || _showingPrivacy || !LaunchIntent.privacyActions.contains(action)) return;
    _showingPrivacy = true;
    try {
      await PrivacyScreen.open(context);
    } finally {
      _showingPrivacy = false;
    }
    if (leaveAfter) await SystemNavigator.pop();
  }

  bool _askingTimer = false;

  /// 타이머가 오래 켜져 있으면 깜빡한 건 아닌지 물어요. 다른 창이 떠 있으면 닫힌 뒤(다음 1분)에 물어요.
  void _maybeAskLongTimer() {
    if (_askingTimer || widget.controller.longRunningTimer == null) return;
    _askingTimer = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final route = mounted ? ModalRoute.of(context) : null;
        if (route == null || !route.isCurrent || _showingChanges || _showingPrivacy) return;
        await askAboutLongTimer(context, widget.controller);
      } finally {
        _askingTimer = false;
      }
    });
  }

  /// 앱을 열었을 때 바뀐 일정이 있으면 "일정 변경" 화면을 띄워요.
  void _maybeShowChanges() {
    final c = widget.controller;
    if (_showingChanges || c.changes.isEmpty || c.needsSetup) return;
    final key = changesSignature(c.changes);
    if (key == _shownChanges) return;
    _shownChanges = key;
    WidgetsBinding.instance.addPostFrameCallback((_) => _openChanges());
  }

  Future<void> _openChanges() async {
    final c = widget.controller;
    if (_showingChanges || !mounted || c.changes.isEmpty) return;
    _showingChanges = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<bool>(
          builder: (_) => ScheduleChangeScreen(
            changes: c.changes,
            today: c.data.today,
            subjectOf: c.data.subjectOrNull,
            onApply: c.applyChanges,
          ),
        ),
      );
    } finally {
      _showingChanges = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        if (!c.loaded) return const Scaffold(backgroundColor: AppColors.background);
        if (c.needsSetup) return SetupScreen(today: c.clock(), onDone: c.finishSetup);
        return MainShell(controller: c, onOpenChanges: _openChanges);
      },
    );
  }
}

/// [narrowScreenWidth]보다 좁은 화면이면 앱을 [layoutWidth] 폭으로 그리고 화면 폭에 맞게 줄여요.
/// 안전 여백과 키보드 높이도 같은 비율로 바꿔 넘겨서, 줄인 뒤에도 실제 화면의 같은 자리에 맞아요.
class _FitNarrowScreen extends StatelessWidget {
  const _FitNarrowScreen({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final width = mq.size.width;
    if (width <= 0 || width >= narrowScreenWidth) return child;
    final k = layoutWidth / width;
    final size = mq.size * k;
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery(
          data: mq.copyWith(
            size: size,
            padding: mq.padding * k,
            viewPadding: mq.viewPadding * k,
            viewInsets: mq.viewInsets * k,
            systemGestureInsets: mq.systemGestureInsets * k,
            devicePixelRatio: mq.devicePixelRatio / k,
          ),
          child: child,
        ),
      ),
    );
  }
}
