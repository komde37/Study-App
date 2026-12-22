import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../data/health/health_source.dart';
import '../../data/health/health_sync.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';
import '../home/widgets/small_tiles.dart' show HealthKind;

/// 건강 탭 "연결 확인" 창. 지난 29일을 다시 읽고, 항목마다 허용했는지와 넘어온 기록을 보여 줘요.
///
/// 삼성 헬스 기록이 안 보일 때 어디서 막혔는지(앱 권한, 삼성 헬스 동기화, 기록 자체가 없음) 폰에서 바로 알 수 있어요.
Future<void> showHealthCheck(BuildContext context, HomeController controller) => showAppSheet<void>(
  context,
  title: '연결 확인',
  builder: (_) => HealthCheckView(controller: controller),
);

class HealthCheckView extends StatefulWidget {
  const HealthCheckView({super.key, required this.controller});

  final HomeController controller;

  @override
  State<HealthCheckView> createState() => _HealthCheckViewState();
}

class _HealthCheckViewState extends State<HealthCheckView> {
  late Future<HealthCheck> _check = widget.controller.checkHealth();

  void _run(Future<HealthCheck> Function() action) {
    final next = action();
    setState(() {
      _check = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<HealthCheck>(
      future: _check,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const _Reading();
        }
        final result = snap.data;
        if (result == null) {
          return _Failed(error: snap.error, onRetry: () => _run(widget.controller.checkHealth));
        }
        return _Result(
          check: result,
          onAllow: () => _run(widget.controller.allowMissingHealthItems),
          onRetry: () => _run(widget.controller.checkHealth),
        );
      },
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Row(
      children: [
        const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
        const SizedBox(width: 12),
        Expanded(
          child: Text('Health Connect에서 지난 29일을 읽는 중이에요', style: AppType.text(15, color: AppColors.inkMuted)),
        ),
      ],
    ),
  );
}

class _Failed extends StatelessWidget {
  const _Failed({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final detail = '$error';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('건강앱에서 읽지 못했어요. 잠시 뒤 다시 해 주세요.', style: AppType.text(15, weight: FontWeight.w700)),
        const SizedBox(height: 6),
        // 팀에 알려 줄 때 쓰도록 오류 내용을 짧게 보여 줘요.
        Text(
          detail.length > 160 ? '${detail.substring(0, 160)}…' : detail,
          style: AppType.text(12, color: AppColors.inkMuted),
        ),
        const SizedBox(height: 16),
        AppButton(label: '다시 확인하기', onPressed: onRetry),
      ],
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.check, required this.onAllow, required this.onRetry});

  final HealthCheck check;
  final VoidCallback onAllow;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final hrvEmpty = check.isGranted(HealthItem.hrv) && check.daysWithData[HealthItem.hrv] == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${Fmt.time(check.readAt)}에 지난 ${check.dayCount}일을 다시 읽었어요.',
          style: AppType.text(13, color: AppColors.inkMuted),
        ),
        const SizedBox(height: 8),
        for (final item in HealthItem.values) _ItemRow(item: item, check: check),
        const SizedBox(height: 12),
        if (check.missing.isNotEmpty) ...[
          const _Hint('허용하지 않은 항목은 읽을 수 없어요. 허용 창이 뜨지 않으면 Health Connect 앱에서 이 앱의 권한을 켜 주세요.'),
          const SizedBox(height: 12),
          AppButton(label: '빠진 항목 허용하기', onPressed: onAllow),
          const SizedBox(height: 8),
        ] else if (!check.anyData) ...[
          const _Hint('Health Connect에 아직 기록이 없어요. 삼성 헬스 › 설정 › Health Connect에서 동기화가 켜져 있는지 확인해 주세요.'),
          const SizedBox(height: 12),
        ],
        if (hrvEmpty && check.anyData) ...[
          const _Hint('회복(HRV)은 HRV를 Health Connect에 기록하는 앱이나 워치가 있어야 채워져요. 없으면 수면과 활동만으로 계산해요.'),
          const SizedBox(height: 12),
        ],
        AppButton(label: '다시 확인하기', quiet: true, onPressed: onRetry),
      ],
    );
  }
}

/// 항목 한 줄: 아이콘, 이름, 그리고 "29일 중 29일 · 삼성 헬스" 또는 "허용 안 됨".
class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item, required this.check});

  final HealthItem item;
  final HealthCheck check;

  HealthKind get _kind => switch (item) {
    HealthItem.sleep => HealthKind.sleep,
    HealthItem.workout => HealthKind.workout,
    HealthItem.steps => HealthKind.steps,
    HealthItem.hrv => HealthKind.recovery,
  };

  @override
  Widget build(BuildContext context) {
    final granted = check.isGranted(item);
    final days = check.daysWithData[item]!;
    final apps = [for (final id in check.sources[item]!) healthAppName(id)]..sort();
    final detail = !granted
        ? '허용 안 됨'
        : days == 0
        ? '기록 없음'
        : '${check.dayCount}일 중 $days일 기록${apps.isEmpty ? '' : ' · ${apps.join(', ')}'}';
    final name = item == HealthItem.hrv ? '회복(HRV)' : _kind.label;
    return Semantics(
      container: true,
      label: '$name, $detail',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(_kind.icon, size: 20, color: granted ? AppColors.ink : AppColors.alert),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: AppType.text(15, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(detail, style: AppType.text(13, color: granted ? AppColors.inkMuted : AppColors.alert)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: AppColors.tile, borderRadius: BorderRadius.circular(AppRadius.smallTile)),
    child: Text(text, style: AppType.text(13).copyWith(height: 1.45)),
  );
}

/// 기록을 쓴 앱의 이름. 잘 알려진 앱만 이름으로 바꾸고, 나머지는 패키지 이름 그대로 보여 줘요.
String healthAppName(String id) => switch (id) {
  'com.sec.android.app.shealth' => '삼성 헬스',
  'com.google.android.apps.fitness' => 'Google 피트니스',
  _ => id,
};
