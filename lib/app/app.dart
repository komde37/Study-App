import 'package:material_ui/material_ui.dart';

import '../design/theme.dart';
import '../design/tokens.dart';
import '../features/home/home_screen.dart';
import '../features/home/home_state.dart';
import '../features/setup/setup_screen.dart';
import 'home_controller.dart';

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
      locale: const Locale('ko', 'KR'),
      supportedLocales: const [Locale('ko', 'KR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: c != null ? _LiveHome(controller: c) : HomeScreen(data: home ?? HomeViewData.sample()),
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

  @override
  void initState() {
    super.initState();
    // Health Connect 설치나 권한 화면에서 돌아오면 다시 확인해요. 날짜가 바뀌었어도 새로 그려요.
    _lifecycle = AppLifecycleListener(onResume: widget.controller.refresh);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        if (!c.loaded) return const Scaffold(backgroundColor: AppColors.background);
        if (c.needsSetup) return SetupScreen(today: c.clock(), onDone: c.finishSetup);
        return HomeScreen(data: c.data, controller: c);
      },
    );
  }
}
