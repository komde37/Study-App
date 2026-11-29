import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import '../../design/typography.dart';

/// GitHub Actions가 APK를 만들 때 넣는 빌드 번호(실행 번호-커밋 앞 7자리). 직접 빌드하면 비어 있어요.
/// 휴대폰에서 문제가 생겼을 때 어느 빌드인지 알려 주는 데 써요.
const appBuild = String.fromEnvironment('APP_BUILD');

/// 개인정보 처리 안내. 건강 탭과 건강 동의 창에서 열고, 안드로이드 Health Connect 권한 화면의
/// "개인정보 처리방침" 링크로도 열려요.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()));

  static const sections = <(IconData, String, List<String>)>[
    (
      Icons.favorite_border_rounded,
      '읽는 건강 기록',
      ['수면, 운동, 걸음, 심박 변이(HRV)를 읽어요. 안드로이드는 Health Connect, iPhone은 Apple 건강에서 읽기만 하고, 건강앱에 쓰는 것은 없어요.'],
    ),
    (
      Icons.insights_rounded,
      '쓰는 곳',
      ['최근 4주의 내 평소와 오늘을 비교해서 컨디션 점수를 내고, 오늘 공부량 제안과 "지금 할 일" 고르기에 써요.', '광고나 마케팅에는 쓰지 않아요. 진단이나 의료 판단은 하지 않아요.'],
    ),
    (
      Icons.phone_android_rounded,
      '저장과 보관',
      [
        '날마다 요약값(잠잔 시간, 시간별 걸음과 운동 시간, HRV 평균)만 이 휴대폰 안에 저장해요. 평소 기준에 쓰는 최근 29일치만 남기고, 더 오래된 요약은 지워요.',
        '서버가 없어서 건강 기록을 휴대폰 밖으로 보내거나 다른 곳에 주지 않아요. 휴대폰 백업(구글 백업, 새 폰으로 옮기기)에도 넣지 않아요.',
      ],
    ),
    (
      Icons.calendar_month_rounded,
      '캘린더와 알림',
      ['휴대폰 캘린더는 읽기만 해요. 할 일을 일정에 붙이면 그 일정의 이름과 시작 시각을 할 일과 같이 이 휴대폰에 저장해요.', '할 일 알림은 휴대폰 안에서 예약해요.'],
    ),
    (
      Icons.link_off_rounded,
      '동의 철회와 지우기',
      [
        '건강 탭의 "건강앱 연결 끊기"로 언제든 끊을 수 있어요. 안드로이드는 권한을 거두고 저장해 둔 건강 요약도 지워요. iPhone은 설정 앱 › 건강 › 데이터 접근 및 기기에서 끌 수 있어요.',
        '앱을 지우면 이 휴대폰에 저장한 기록이 모두 같이 지워져요.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: AppColors.background,
        elevation: 0,
        leading: IconButton(
          tooltip: '닫기',
          icon: const Icon(Icons.close_rounded, color: AppColors.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.screenX, 0, AppSpace.screenX, 24),
          children: [
            Semantics(
              header: true,
              child: Text('개인정보 처리 안내', style: AppType.text(22, weight: FontWeight.w800)),
            ),
            const SizedBox(height: 6),
            Text('건강 기록은 민감한 정보라서, 무엇을 읽고 어디에 쓰는지 먼저 알려 드려요.', style: AppType.text(14, color: AppColors.inkMuted)),
            for (final (icon, title, paragraphs) in sections) ...[
              const SizedBox(height: AppSpace.section),
              _Section(icon: icon, title: title, paragraphs: paragraphs),
            ],
            const SizedBox(height: AppSpace.section),
            Text(
              appBuild.isEmpty ? '2026년 11월 28일 기준' : '2026년 11월 28일 기준 · 빌드 $appBuild',
              style: AppType.text(12, color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.title, required this.paragraphs});
  final IconData icon;
  final String title;
  final List<String> paragraphs;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: AppColors.tile, borderRadius: BorderRadius.circular(AppRadius.bigTile)),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.bigTilePadding + 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: AppColors.ink),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: AppType.text(17, weight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
            for (final p in paragraphs) ...[
              const SizedBox(height: 8),
              Text(p, style: AppType.text(14, color: AppColors.ink).copyWith(height: 1.5)),
            ],
          ],
        ),
      ),
    );
  }
}
