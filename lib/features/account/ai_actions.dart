import 'package:material_ui/material_ui.dart';

import '../../app/home_controller.dart';
import '../../data/ai/reason_client.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/models.dart';
import '../calendar/day_actions.dart' show showNotice;
import '../home/now_reason.dart';
import 'account_sheet.dart';

/// AI 이유 문구 동의 창. 무엇을 보내고 무엇을 보내지 않는지 보여 줘요. 동의하면 true.
Future<bool> showAiConsentSheet(BuildContext context) async {
  final agreed = await showAppSheet<bool>(context, title: 'AI 이유 문구', builder: (_) => const _AiConsent());
  return agreed ?? false;
}

class _AiConsent extends StatelessWidget {
  const _AiConsent();

  static const sent = [
    '지금 시각과 요일',
    '지금 할 일의 분류 이름, 제목, 시작 시각',
    '분류별 오늘 집중한 시간과 목표(정했을 때)',
    '집중 시간대, 다가오는 날까지 남은 날, 다음 일정까지 남은 시간',
  ];

  static const notSent = ['건강 기록과 컨디션 점수', '캘린더 일정 제목, 다가오는 날 이름', '메모 · 생각 · 회고', '이메일 등 계정 정보'];

  Widget _list(String title, List<String> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: AppType.text(15, weight: FontWeight.w800)),
      const SizedBox(height: 4),
      for (final i in items)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text('· $i', style: AppType.text(14, color: AppColors.inkMuted)),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '"AI로 쓰기"를 누르면 아래 값을 앱 서버를 거쳐 Anthropic의 Claude API로 보내, 지금 할 일을 왜 지금 하면 좋은지 한 문장을 받아요. 하루 3번까지예요.',
          style: AppType.text(15),
        ),
        const SizedBox(height: 14),
        _list('보내는 것', sent),
        const SizedBox(height: 12),
        _list('보내지 않는 것', notSent),
        const SizedBox(height: 12),
        Text(
          '할 일은 지금처럼 앱이 골라요. AI는 이유 문장만 써요. 동의는 목표 탭의 "계정과 AI"에서 언제든 끌 수 있어요.',
          style: AppType.text(13, color: AppColors.inkMuted),
        ),
        const SizedBox(height: 18),
        AppButton(label: '동의하고 쓰기', onPressed: () => Navigator.pop(context, true)),
        const SizedBox(height: 8),
        AppButton(label: '쓰지 않을래요', quiet: true, onPressed: () => Navigator.pop(context, false)),
      ],
    );
  }
}

/// "AI로 쓰기": 로그인 → 동의 → 서버에 한 문장 받기. 못 받으면 문장 틀이 그대로 있고 까닭을 알려 줘요.
Future<void> writeAiReason(BuildContext context, HomeController c, StudyTask task) async {
  final a = c.account;
  if (a == null) return;
  if (!a.signedIn) {
    await showAccountSheet(context, a, why: 'AI 이유 문구는 로그인하면 하루 3번 쓸 수 있어요');
    if (!a.signedIn || !context.mounted) return;
  }
  if (!a.aiConsent) {
    final ok = await showAiConsentSheet(context);
    if (!ok || !context.mounted) return;
    await a.setAiConsent(true);
  }
  final result = await a.writeReason(task, reasonInput(c.data, task));
  if (!context.mounted) return;
  switch (result) {
    case ReasonWritten():
      break;
    case ReasonOutOfQuota(:final quota):
      showNotice(context, '오늘 AI 문구 ${quota.limit}번을 다 썼어요. 내일 다시 쓸 수 있어요');
    case ReasonFailed(:final why):
      showNotice(context, why.message);
  }
}
