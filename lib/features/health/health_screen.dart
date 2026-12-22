import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart' hide Baseline;

import '../../app/home_controller.dart';
import '../../data/health/health_source.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/screen_parts.dart';
import '../../design/widgets/sheet.dart';
import '../../design/widgets/square_tile.dart';
import '../../domain/condition_score.dart';
import '../../domain/format.dart';
import '../home/widgets/big_tiles.dart';
import '../home/widgets/small_tiles.dart';
import 'health_check_sheet.dart';
import 'health_consent.dart';
import 'privacy_screen.dart';

/// 건강 탭: 건강앱 연결 상태, 오늘 값, 내 평소(최근 4주), 개인정보 안내, 연결 끊기.
class HealthScreen extends StatefulWidget {
  const HealthScreen({super.key, required this.controller, this.tabBar});

  final HomeController controller;
  final Widget? tabBar;

  @override
  State<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends State<HealthScreen> {
  /// 연결 끊기는 한 번 더 눌러야 해요.
  bool _confirmDisconnect = false;
  String? _notice;

  bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _disconnect() async {
    if (!_confirmDisconnect) {
      setState(() => _confirmDisconnect = true);
      return;
    }
    final done = await widget.controller.disconnectHealth();
    if (!mounted) return;
    setState(() {
      _confirmDisconnect = false;
      _notice = done ? '연결을 끊고 저장해 둔 건강 요약도 지웠어요.' : '설정 앱 › 건강 › 데이터 접근 및 기기에서 이 앱을 끌 수 있어요.';
    });
  }

  @override
  Widget build(BuildContext context) {
    // 화면 폭에서 바로 구해요(페이지를 LayoutBuilder로 감싸면 움직이는 위젯 때문에 매 프레임 다시 배치돼요).
    final grid = TileGrid.of(context);
    final c = widget.controller;
    final data = c.data;
    final access = data.healthAccess;
    final snapshot = c.healthSnapshot;
    final base = snapshot == null ? null : Baseline.from(snapshot.history);
    final days = snapshot?.history.length ?? 0;
    final VoidCallback? onHealthTap = data.healthPromptTappable ? () => connectHealth(context, c) : null;

    return Scaffold(
      backgroundColor: AppColors.background,
      // 탭 바를 직접 그릴 때(시안 비교)만 본문을 그 뒤까지 펼쳐요. 앱에서는 탭 껍데기(MainShell)가 맡아요.
      extendBody: widget.tabBar != null,
      bottomNavigationBar: widget.tabBar,
      body: CollapsingTitle(
        title: '건강',
        child: SafeArea(
          bottom: false,
          child: Builder(
            builder: (context) {
              return RefreshIndicator.adaptive(
                onRefresh: c.refresh,
                color: AppColors.strong,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    AppSpace.screenX,
                    12,
                    AppSpace.screenX,
                    24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const ScreenTitle('건강'),
                      const SizedBox(height: 6),
                      Text(
                        '수면, 운동, 걸음, 회복을 내 평소(최근 4주)와 비교해서 오늘 컨디션을 보여 주고, 지금 할 일 고르기에 써요.',
                        style: AppType.text(14, color: AppColors.inkMuted),
                      ),
                      const SizedBox(height: AppSpace.section),
                      TileRow(
                        children: [
                          _ConnectTile(
                            size: grid.big,
                            name: _isIos ? 'Apple 건강' : 'Health Connect',
                            access: access,
                            failed: data.healthFailed,
                            onTap: onHealthTap ?? (access == HealthAccess.granted ? c.refresh : null),
                          ),
                          ConditionTile(
                            size: grid.big,
                            condition: data.condition,
                            accent: data.accent.color,
                            prompt: data.healthPrompt,
                            onTap: onHealthTap,
                          ),
                        ],
                      ),
                      const SectionLabel('오늘'),
                      TileRow(
                        children: [
                          HealthTile(
                            size: grid.small,
                            kind: HealthKind.sleep,
                            value: data.todayHealth.sleepMinutes,
                            trend: data.condition.sleepTrend,
                          ),
                          HealthTile(
                            size: grid.small,
                            kind: HealthKind.workout,
                            value: data.todayHealth.workoutMinutes,
                            trend: data.condition.workoutTrend,
                          ),
                          HealthTile(
                            size: grid.small,
                            kind: HealthKind.steps,
                            value: data.todayHealth.steps,
                            trend: data.condition.stepsTrend,
                          ),
                          HealthTile(
                            size: grid.small,
                            kind: HealthKind.recovery,
                            value: data.todayHealth.hrv,
                            trend: data.condition.recoveryTrend,
                          ),
                        ],
                      ),
                      SectionLabel(days == 0 ? '내 평소 · 기록 모으는 중' : '내 평소 · 최근 $days일'),
                      TileRow(
                        children: [
                          _StatTile(
                            size: grid.small,
                            icon: HealthKind.sleep.icon,
                            value: base?.sleep == null ? '—' : Fmt.hoursMinutes(base!.sleep!),
                            label: '수면',
                          ),
                          _StatTile(
                            size: grid.small,
                            icon: HealthKind.workout.icon,
                            value: base?.workout == null ? '—' : Fmt.duration(base!.workout!),
                            label: '하루 운동',
                          ),
                          _StatTile(
                            size: grid.small,
                            icon: HealthKind.steps.icon,
                            value: base?.steps == null ? '—' : Fmt.steps(base!.steps!),
                            label: '이 시각',
                            spoken: '평소 이 시각까지 걸음',
                          ),
                          _StatTile(
                            size: grid.small,
                            icon: HealthKind.recovery.icon,
                            value: base?.hrv == null ? '—' : base!.hrv!.round().toString(),
                            label: '회복 HRV',
                            spoken: '평소 심박 변이',
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.section + 4),
                      TileRow(
                        children: [
                          if (_isIos)
                            NoteTile(
                              size: grid.big,
                              icon: Icons.watch_outlined,
                              title: '워치가 없으면',
                              body: '회복(HRV)은 워치가 있어야 기록돼요. 없으면 수면과 활동만으로 컨디션을 계산해요.',
                            )
                          else if (access == HealthAccess.granted)
                            NoteTile(
                              size: grid.big,
                              icon: Icons.fact_check_outlined,
                              title: '연결 확인',
                              body: '기록이 안 보이면 눌러서 허용한 항목과 넘어온 기록을 확인해요.',
                              onTap: () => showHealthCheck(context, c),
                            )
                          else
                            NoteTile(
                              size: grid.big,
                              icon: Icons.sync_rounded,
                              title: '삼성 헬스를 쓰면',
                              body: '삼성 헬스 › 설정 › Health Connect에서 동기화를 켜야 수면과 운동 기록이 넘어와요.',
                            ),
                          NoteTile(
                            size: grid.big,
                            icon: Icons.lock_outline_rounded,
                            title: '기록은 폰 안에서만',
                            body: '건강 기록은 이 휴대폰 안에서만 계산하고 밖으로 보내지 않아요. 진단이나 의료 판단은 하지 않아요.',
                            onTap: () => PrivacyScreen.open(context),
                          ),
                        ],
                      ),
                      if (_notice != null) ...[
                        const SizedBox(height: AppSpace.section),
                        Text(_notice!, style: AppType.text(13, color: AppColors.inkMuted)),
                      ],
                      if (access == HealthAccess.granted) ...[
                        const SizedBox(height: AppSpace.section + 4),
                        AppButton(
                          label: _confirmDisconnect ? '한 번 더 누르면 끊어요' : '건강앱 연결 끊기',
                          danger: true,
                          onPressed: _disconnect,
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 연결 상태 큰 타일(검은 바탕).
class _ConnectTile extends StatelessWidget {
  const _ConnectTile({required this.size, required this.name, required this.access, required this.failed, this.onTap});

  final double size;
  final String name;
  final HealthAccess? access;
  final bool failed;
  final VoidCallback? onTap;

  (String, IconData) get _status {
    if (failed) return ('다시 불러오기', Icons.refresh_rounded);
    return switch (access) {
      HealthAccess.granted => ('연결됨', Icons.check_circle_rounded),
      HealthAccess.needsPermission => ('연결하기', Icons.add_link_rounded),
      HealthAccess.needsInstall => ('설치하기', Icons.download_rounded),
      HealthAccess.unsupported => ('이 휴대폰은 안 돼요', Icons.block_rounded),
      null => ('확인하는 중', Icons.more_horiz_rounded),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (status, icon) = _status;
    return SquareTile(
      size: size,
      color: AppColors.strong,
      radius: AppRadius.bigTile,
      padding: AppSpace.bigTilePadding,
      onTap: onTap,
      semanticLabel: '$name, $status',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.favorite_rounded, size: 22, color: AppColors.onStrong),
            const Spacer(),
            Text(
              name,
              style: AppType.text(17, weight: FontWeight.w800, color: AppColors.onStrong),
              maxLines: 2,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(icon, size: 16, color: AppColors.onStrongMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    status,
                    style: AppType.text(13, weight: FontWeight.w700, color: AppColors.onStrongMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 평소 값 작은 타일: 아이콘, 값, 이름.
class _StatTile extends StatelessWidget {
  const _StatTile({required this.size, required this.icon, required this.value, required this.label, this.spoken});

  final double size;
  final IconData icon;
  final String value;
  final String label;
  final String? spoken;

  @override
  Widget build(BuildContext context) {
    return SquareTile(
      size: size,
      color: AppColors.background,
      borderColor: AppColors.tile,
      radius: AppRadius.smallTile,
      padding: AppSpace.smallTilePadding,
      semanticLabel: '평소 ${spoken ?? label} $value',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, size: 18, color: AppColors.inkMuted),
            TileFooter(
              children: [
                Text(value, style: AppType.number(17)),
                Text(label, style: AppType.text(12, color: AppColors.inkMuted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
