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
      [
        '최근 4주의 내 평소와 오늘을 비교해서 컨디션 점수를 내고, "지금 할 일" 고르기와 하루 집중 목표 제안(목표를 정했을 때만)에 써요.',
        '광고나 마케팅에는 쓰지 않아요. 진단이나 의료 판단은 하지 않아요.',
      ],
    ),
    (
      Icons.phone_android_rounded,
      '저장과 보관',
      [
        '날마다 요약값(잠잔 시간, 시간별 걸음과 운동 시간, HRV 평균)만 이 휴대폰 안에 저장해요. 평소 기준에 쓰는 최근 29일치만 남기고, 더 오래된 요약은 지워요.',
        '건강 기록과 컨디션 점수는 휴대폰 밖으로 보내거나 다른 곳에 주지 않아요. 로그인해서 기록을 맞출 때도, AI 이유 문구를 쓸 때도 보내지 않아요. 휴대폰 백업(구글 백업, 새 폰으로 옮기기)에도 넣지 않아요.',
      ],
    ),
    (
      Icons.calendar_month_rounded,
      '캘린더와 알림',
      ['휴대폰 캘린더는 읽기만 해요. 할 일을 일정에 붙이면 그 일정의 이름과 시작 시각을 할 일과 같이 이 휴대폰에 저장해요.', '할 일 알림은 휴대폰 안에서 예약해요.'],
    ),
    (
      Icons.cloud_sync_outlined,
      '계정과 AI(고를 때만)',
      [
        '로그인하지 않으면 모든 기록이 이 휴대폰 안에만 있어요. 이메일로 받은 코드로 로그인하면 다가오는 날과 집중 목표 설정, 분류, 할 일, 타이머 기록, 빠른 기록과 회고를 앱 서버(Supabase)에 올려 다른 폰과 맞춰요. 캘린더 일정과 알림 설정은 올리지 않아요.',
        '"AI로 쓰기"는 동의한 뒤 누를 때만 지금 시각과 요일, 지금 할 일의 분류 · 제목 · 시작 시각, 분류별 오늘 집중한 시간과 목표, 집중 시간대, 다가오는 날까지 남은 날, 다음 일정까지 남은 시간을 앱 서버를 거쳐 Anthropic의 Claude API로 보내요. 일정 제목, 다가오는 날 이름, 메모와 이메일은 보내지 않아요.',
        '앱 서버는 보낸 값과 받은 문장을 저장하지 않고, 하루에 몇 번 썼는지만 세요.',
      ],
    ),
    (
      Icons.link_off_rounded,
      '동의 철회와 지우기',
      [
        '건강 탭의 "건강앱 연결 끊기"로 언제든 끊을 수 있어요. 안드로이드는 권한을 거두고 저장해 둔 건강 요약도 지워요. iPhone은 설정 앱 › 건강 › 데이터 접근 및 기기에서 끌 수 있어요.',
        '앱을 지우면 이 휴대폰에 저장한 기록이 모두 같이 지워져요.',
        'AI 이유 문구 동의는 목표 탭의 "계정과 AI"에서 끌 수 있어요. 같은 곳의 계정 창에서 "계정 삭제"를 누르면 서버의 계정과 올린 기록이 지워지고, 이 휴대폰의 기록은 남아요.',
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
              appBuild.isEmpty ? '2026년 12월 5일 기준' : '2026년 12월 5일 기준 · 빌드 $appBuild',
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
