import 'package:material_ui/material_ui.dart';

import '../../../design/tokens.dart';

enum AppTab {
  home('홈', Icons.home_outlined, Icons.home),
  calendar('캘린더', Icons.calendar_today_outlined, Icons.calendar_today),
  timer('타이머', Icons.timer_outlined, Icons.timer),
  health('건강', Icons.monitor_heart_outlined, Icons.monitor_heart),
  goal('목표', Icons.flag_outlined, Icons.flag);

  const AppTab(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// 아래 탭 바. 아이콘만 보이고 이름은 화면 읽기와 길게 누르기로 알려 줘요.
class AppTabBar extends StatelessWidget {
  const AppTabBar({super.key, required this.current, this.onSelect, this.badges = const {}});

  final AppTab current;
  final ValueChanged<AppTab>? onSelect;

  /// 빨간 점을 붙일 탭(답하지 않은 목표 제안, 바뀐 일정).
  final Set<AppTab> badges;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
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
              for (final tab in AppTab.values)
                Semantics(
                  hint: badges.contains(tab) ? '확인할 것이 있어요' : null,
                  child: IconButton(
                    tooltip: tab.label,
                    onPressed: onSelect == null ? null : () => onSelect!(tab),
                    isSelected: tab == current,
                    icon: _dot(tab, Icon(tab.icon, color: AppColors.inkFaint)),
                    selectedIcon: _dot(tab, Icon(tab.selectedIcon, color: AppColors.ink)),
                    disabledColor: tab == current ? AppColors.ink : AppColors.inkFaint,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(AppTab tab, Widget icon) =>
      Badge(isLabelVisible: badges.contains(tab), smallSize: 8, backgroundColor: AppColors.alert, child: icon);
}
