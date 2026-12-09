import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../data/health/health_source.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import 'privacy_screen.dart';

/// 컨디션·건강 타일이나 건강 탭에서 연결을 눌렀을 때.
/// 건강 기록은 민감정보라 권한을 묻기 전에 무엇을 읽고 어디에 쓰는지 보여 주고 따로 동의를 받아요.
Future<void> connectHealth(BuildContext context, HomeController c) async {
  if (c.access == HealthAccess.needsPermission && !c.healthConsent) {
    final agreed = await showHealthConsentSheet(context);
    if (agreed == true) await c.agreeToHealthAndConnect();
    return;
  }
  await c.connect();
}

/// 건강 기록 읽기 동의 창. 동의하면 true, 그냥 닫으면 null.
Future<bool?> showHealthConsentSheet(BuildContext context) =>
    showAppSheet<bool>(context, title: '건강 기록 읽기 동의', builder: (_) => const _ConsentForm());

class _ConsentForm extends StatelessWidget {
  const _ConsentForm();

  static const _rows = <(IconData, String, String)>[
    (Icons.favorite_border_rounded, '읽는 것', '수면, 운동, 걸음, 심박 변이(HRV)'),
    (Icons.insights_rounded, '쓰는 곳', '컨디션 점수, 지금 할 일 고르기, 집중 목표 제안(정했을 때만)'),
    (Icons.phone_android_rounded, '보관', '하루 요약만 이 휴대폰에 저장하고 밖으로 보내지 않아요'),
    (Icons.link_off_rounded, '끊기', '건강 탭에서 언제든 끊고, 저장한 요약도 지울 수 있어요'),
  ];

  @override
  Widget build(BuildContext context) {
    final android = defaultTargetPlatform == TargetPlatform.android;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (icon, label, text) in _rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Semantics(
              container: true,
              label: '$label: $text',
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: AppColors.tile, borderRadius: BorderRadius.circular(12)),
                    child: Icon(icon, size: 20, color: AppColors.ink),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: AppType.text(13, weight: FontWeight.w700, color: AppColors.inkMuted),
                        ),
                        Text(text, style: AppType.text(15, weight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (android)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              '삼성 헬스를 쓰면 삼성 헬스 › 설정 › Health Connect에서 동기화를 켜야 기록이 넘어와요.',
              style: AppType.text(13, color: AppColors.inkMuted).copyWith(height: 1.4),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => PrivacyScreen.open(context),
            style: TextButton.styleFrom(foregroundColor: AppColors.ink, padding: EdgeInsets.zero),
            child: Text(
              '개인정보 처리 안내 자세히 보기',
              style: AppType.text(14, weight: FontWeight.w700).copyWith(decoration: TextDecoration.underline),
            ),
          ),
        ),
        const SizedBox(height: 12),
        AppButton(label: '동의하고 연결하기', onPressed: () => Navigator.pop(context, true)),
      ],
    );
  }
}
