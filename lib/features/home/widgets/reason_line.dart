import 'package:material_ui/material_ui.dart';

import '../../../app/account_controller.dart';
import '../../../design/tokens.dart';
import '../../../design/typography.dart';
import '../../../domain/models.dart';
import '../home_state.dart';
import '../now_reason.dart';

/// "지금 할 일" 카드 아래 이유 한 줄. 기본은 문장 틀이고, AI로 받은 문장이 있으면 그걸 보여 줘요.
///
/// 서버가 있는 빌드([account]가 있음)에서는 오른쪽에 "AI로 쓰기"(오늘 남은 횟수)가 붙어요.
/// 이 할 일에 이미 받은 문장이 있으면 버튼은 숨겨요(할 일이 바뀔 때까지 다시 부르지 않아요).
class NowReasonLine extends StatelessWidget {
  const NowReasonLine({super.key, required this.data, required this.task, this.account, this.onAi});

  final HomeViewData data;
  final StudyTask task;
  final AccountController? account;
  final VoidCallback? onAi;

  @override
  Widget build(BuildContext context) {
    final a = account;
    if (a == null) return _line(templateReason(data, task), fromAi: false);
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final ai = a.aiReasonFor(task);
        return _line(
          ai ?? templateReason(data, task),
          fromAi: ai != null,
          button: ai != null || onAi == null
              ? null
              : _AiButton(remaining: a.signedIn ? a.quota?.remaining : null, busy: a.writing, onTap: onAi!),
        );
      },
    );
  }

  Widget _line(String text, {required bool fromAi, Widget? button}) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Icon(
            fromAi ? Icons.auto_awesome_rounded : Icons.lightbulb_outline_rounded,
            size: 16,
            color: AppColors.inkMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              label: fromAi ? '이유, AI가 쓴 문장: $text' : '이유: $text',
              excludeSemantics: true,
              child: Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.text(14, weight: FontWeight.w600, color: AppColors.inkMuted),
              ),
            ),
          ),
          if (button != null) ...[const SizedBox(width: 8), button],
        ],
      ),
    );
  }
}

/// "AI로 쓰기 · 2" 알약 버튼. 누르기 쉬운 높이(48)는 지켜요.
class _AiButton extends StatelessWidget {
  const _AiButton({required this.remaining, required this.busy, required this.onTap});
  final int? remaining;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = remaining;
    final label = r == null ? 'AI로 쓰기' : 'AI로 쓰기 · $r';
    return Semantics(
      button: true,
      label: r == null ? 'AI로 이유 쓰기' : 'AI로 이유 쓰기, 오늘 $r번 남음',
      excludeSemantics: true,
      onTap: busy ? null : onTap,
      child: SizedBox(
        height: 48,
        child: Center(
          child: Material(
            color: AppColors.tile,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: busy ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: busy
                    ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(label, style: AppType.text(13, weight: FontWeight.w800)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
