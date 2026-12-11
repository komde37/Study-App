import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../../app/account_controller.dart';
import '../../data/account/account_service.dart';
import '../../design/tokens.dart';
import '../../design/typography.dart';
import '../../design/widgets/sheet.dart';
import '../../domain/format.dart';

/// 계정 창. 로그인 전에는 이메일 → 6자리 코드, 로그인한 뒤에는 동기화 상태 · 지금 맞추기 · 로그아웃 · 계정 삭제.
///
/// [why]는 다른 화면에서 로그인이 필요해 열었을 때 맨 위에 보여 줄 말이에요(예: AI 이유 문구).
Future<void> showAccountSheet(BuildContext context, AccountController account, {String? why}) {
  return showAppSheet<void>(
    context,
    title: '계정',
    builder: (_) => _AccountForm(account: account, why: why),
  );
}

class _AccountForm extends StatefulWidget {
  const _AccountForm({required this.account, this.why});
  final AccountController account;
  final String? why;

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  bool _confirmDelete = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = e.problem.message);
    } catch (_) {
      if (mounted) setState(() => _error = AccountProblem.failed.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() => _run(() async {
    await widget.account.sendCode(_email.text);
    if (mounted) setState(() => _codeSent = true);
  });

  /// 다른 화면이 로그인하러 연 창([_AccountForm.why])이면, 로그인하자마자 닫아 하던 일로 돌아가요.
  Future<void> _verify() => _run(() async {
    await widget.account.verifyCode(_email.text, _code.text);
    if (mounted && widget.why != null) Navigator.of(context).pop();
  });

  bool get _emailOk => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());
  bool get _codeOk => RegExp(r'^\d{6}$').hasMatch(_code.text.trim());

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.account,
      builder: (context, _) => widget.account.signedIn ? _signedIn(context) : _signIn(context),
    );
  }

  Widget _note(String text) => Text(text, style: AppType.text(14, color: AppColors.inkMuted));

  Widget _errorText() {
    final e = _error;
    if (e == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Semantics(
        liveRegion: true,
        child: Text(
          e,
          style: AppType.text(14, weight: FontWeight.w700, color: AppColors.sunday),
        ),
      ),
    );
  }

  Widget _signIn(BuildContext context) {
    final why = widget.why;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (why != null) ...[Text(why, style: AppType.text(15, weight: FontWeight.w700)), const SizedBox(height: 8)],
        _note('이메일로 받은 6자리 코드로 로그인해요. 로그인하면 일정과 기록을 다른 폰과 맞추고, AI 이유 문구를 하루 3번 쓸 수 있어요.'),
        const SizedBox(height: 16),
        if (!_codeSent) ...[
          AppTextField(
            controller: _email,
            hint: '이메일',
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.send,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _emailOk && !_busy ? _sendCode() : null,
          ),
          const SizedBox(height: 16),
          AppButton(label: '코드 받기', onPressed: _emailOk && !_busy ? _sendCode : null),
        ] else ...[
          Text('${_email.text.trim()}로 보낸 6자리 코드를 넣어요', style: AppType.text(15, weight: FontWeight.w700)),
          const SizedBox(height: 10),
          AppTextField(
            controller: _code,
            hint: '6자리 코드',
            autofocus: true,
            maxLength: 6,
            // 메일에서 복사한 코드에 빈칸("123 456")이 섞여도 6자리로 잘리기 전에 숫자만 남겨요.
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _codeOk && !_busy ? _verify() : null,
          ),
          const SizedBox(height: 16),
          AppButton(label: '로그인', onPressed: _codeOk && !_busy ? _verify : null),
          const SizedBox(height: 8),
          AppButton(
            label: '다른 이메일로 · 코드 다시 받기',
            quiet: true,
            onPressed: _busy
                ? null
                : () => setState(() {
                    _codeSent = false;
                    _code.clear();
                    _error = null;
                  }),
          ),
        ],
        _errorText(),
      ],
    );
  }

  Widget _signedIn(BuildContext context) {
    final a = widget.account;
    final last = a.lastSync;
    final status = a.syncing
        ? '맞추는 중…'
        : a.syncFailed
        ? '맞추지 못했어요. 인터넷을 확인해 주세요'
        : last == null
        ? '아직 맞추지 않았어요'
        : '${Fmt.time(last)}에 맞췄어요';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          a.account?.email ?? '로그인함',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.text(18, weight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Semantics(
          liveRegion: true,
          child: Text(status, style: AppType.text(15, weight: FontWeight.w700)),
        ),
        const SizedBox(height: 10),
        _note('다가오는 날과 집중 목표 설정, 분류, 할 일, 타이머 기록, 빠른 기록과 회고를 다른 폰과 맞춰요. 고칠 때마다, 앱을 열 때마다 저절로 맞춰요. 건강 기록은 보내지 않아요.'),
        const SizedBox(height: 16),
        AppButton(label: '지금 맞추기', quiet: true, onPressed: a.syncing || _busy ? null : a.requestSync),
        const SizedBox(height: 8),
        AppButton(label: '로그아웃', quiet: true, onPressed: _busy ? null : () => _run(a.signOut)),
        const SizedBox(height: 8),
        AppButton(
          label: _confirmDelete ? '서버의 계정과 기록이 지워져요(이 폰의 기록은 남아요). 한 번 더 누르면 지워요' : '계정 삭제',
          danger: true,
          onPressed: _busy
              ? null
              : () {
                  if (_confirmDelete) {
                    _run(a.deleteAccount);
                  } else {
                    setState(() => _confirmDelete = true);
                  }
                },
        ),
        _errorText(),
      ],
    );
  }
}
