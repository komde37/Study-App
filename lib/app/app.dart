import 'package:material_ui/material_ui.dart';

import '../design/theme.dart';
import '../features/home/home_screen.dart';
import '../features/home/home_state.dart';

class StudyPlannerApp extends StatelessWidget {
  const StudyPlannerApp({super.key, this.home});

  /// 테스트에서 홈 데이터를 바꿔 끼울 때 써요.
  final HomeViewData? home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '수험 플래너',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: HomeScreen(data: home ?? HomeViewData.sample()),
    );
  }
}
