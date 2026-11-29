import 'package:material_ui/material_ui.dart';

import '../../data/health_controller.dart';
import '../../data/health_gateway.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../../domain/baseline.dart';
import '../../domain/dates.dart';

/// 건강앱 연결 화면. 읽기만 하고 건강앱에 쓰지 않아요.
class HealthScreen extends StatelessWidget {
  const HealthScreen({super.key, required this.health});

  final HealthController health;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: health,
      builder: (context, _) {
        final h = health;
        final data = h.data;
        final (String title, String body) = switch (h.access) {
          HealthAccess.unknown => ('확인하는 중', '이 기기에서 건강앱을 쓸 수 있는지 보고 있어요.'),
          HealthAccess.unavailable => (
            '이 기기에서는 연결할 수 없어요',
            Theme.of(context).platform == TargetPlatform.iOS
                ? '이 빌드에서는 건강 앱(HealthKit)을 쓸 수 없어요. 홈의 건강 값은 예시로 보여요.'
                : 'Health Connect는 안드로이드 9 이상의 개인 프로필에서만 쓸 수 있어요. 홈의 건강 값은 예시로 보여요.',
          ),
          HealthAccess.needsInstall => (
            'Health Connect가 필요해요',
            '안드로이드 13 이하에서는 Play 스토어에서 Health Connect를 설치하거나 업데이트해야 해요.',
          ),
          HealthAccess.notConnected => (
            '건강앱을 연결해 주세요',
            '수면, 운동, 걸음, 심박변이도(HRV)를 읽어 내 평소 기준(최근 28일)과 비교해요. 읽기만 하고 건강앱에 쓰지 않아요.',
          ),
          HealthAccess.connected => (
            '연결됐어요',
            h.syncedAt == null
                ? '값을 읽는 중이에요.'
                : '${hhmm(h.syncedAt!.hour * 60 + h.syncedAt!.minute)}에 마지막으로 읽었어요.',
          ),
        };
        final baselineDays = data?.history.length ?? 0;
        final baseline = data == null
            ? null
            : HealthBaseline.fromHistory(data.history);

        return CollapsingTitle(
          title: '건강',
          child: SafeArea(
            bottom: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Text(
                  '건강',
                  style: AppText.body(
                    size: 28,
                    weight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: ShapeDecoration(
                    color: AppColors.tile,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(AppRadius.small),
                    ),
                  ),
                  // 연결 상태가 바뀌면 내용이 부드럽게 바뀌고 카드 높이도 따라가요.
                  child: AnimatedSize(
                    duration: Motion.of(context, Motion.medium),
                    curve: Motion.emphasized,
                    alignment: Alignment.topCenter,
                    child: AnimatedSwitcher(
                      duration: Motion.of(context, Motion.medium),
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previous, ?current],
                      ),
                      child: Column(
                        key: ValueKey(h.access),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            title,
                            style: AppText.body(
                              size: 17,
                              weight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            body,
                            style: AppText.body(
                              size: 14,
                              color: AppColors.subText,
                              height: 1.5,
                            ),
                          ),
                          if (h.error != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              h.error!,
                              style: AppText.body(
                                size: 13,
                                color: AppColors.sunday,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          if (h.access == HealthAccess.notConnected)
                            _Action(
                              label: '건강앱 연결',
                              busy: h.busy,
                              onPressed: h.connect,
                            ),
                          if (h.access == HealthAccess.needsInstall)
                            _Action(
                              label: 'Health Connect 설치',
                              busy: h.busy,
                              onPressed: h.install,
                            ),
                          if (h.access == HealthAccess.connected)
                            _Action(
                              label: '다시 읽기',
                              busy: h.busy,
                              onPressed: h.refresh,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: Motion.of(context, Motion.long),
                  curve: Motion.emphasized,
                  alignment: Alignment.topCenter,
                  child: data == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1),
                            duration: Motion.of(context, Motion.long),
                            curve: Motion.emphasized,
                            builder: (context, t, child) => Opacity(
                              opacity: t,
                              child: Transform.translate(
                                offset: Offset(0, (1 - t) * 16),
                                child: child,
                              ),
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: AppColors.tile,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.small,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _Row(
                                    '어젯밤 수면',
                                    '${data.today.sleepMinutes ~/ 60}시간 ${data.today.sleepMinutes % 60}분',
                                    baseline == null
                                        ? null
                                        : '평소 ${(baseline.sleepMinutes / 60).toStringAsFixed(1)}시간',
                                  ),
                                  _Row(
                                    '어제 운동',
                                    '${data.today.exerciseMinutes}분',
                                    baseline == null
                                        ? null
                                        : '평소 ${baseline.exerciseMinutes.round()}분',
                                  ),
                                  _Row(
                                    '오늘 걸음',
                                    '${data.today.steps}',
                                    baseline == null
                                        ? null
                                        : '평소 같은 시각 ${baseline.steps.round()}',
                                  ),
                                  _Row(
                                    'HRV',
                                    data.today.hrv == null
                                        ? '기록 없음'
                                        : '${data.today.hrv!.round()}ms',
                                    baseline?.hrv == null
                                        ? null
                                        : '평소 ${baseline!.hrv!.round()}ms',
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    baselineDays >= minDaysForBaseline
                                        ? '평소 기준: 기록이 있는 최근 $baselineDays일'
                                        : '평소 기준을 만드는 중이에요($baselineDays/$minDaysForBaseline일). 7일이 모이면 컨디션 점수가 나와요.',
                                    style: AppText.body(
                                      size: 12,
                                      color: AppColors.subText,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 16),
                Text(
                  '삼성 헬스를 쓰면 삼성 헬스 설정에서 Health Connect 동기화를 켜야 값이 들어와요. '
                  '워치가 없으면 HRV가 없어서 회복 타일이 숨겨지고, 컨디션 점수는 수면 0.7, 활동 0.3으로 계산해요.',
                  style: AppText.body(
                    size: 12,
                    color: AppColors.subText,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.strong,
          minimumSize: const Size.fromHeight(48),
        ),
        child: Swap(
          value: busy,
          child: Text(
            busy ? '잠시만요…' : label,
            style: AppText.body(
              size: 15,
              weight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.name, this.value, this.base);

  final String name;
  final String value;
  final String? base;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(name, style: AppText.body(size: 14))),
          if (base != null) ...[
            Text(
              base!,
              style: AppText.body(size: 12, color: AppColors.subText),
            ),
            const SizedBox(width: 10),
          ],
          Text(value, style: AppText.number(size: 16)),
        ],
      ),
    );
  }
}
