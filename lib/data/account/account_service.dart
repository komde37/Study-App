import 'dart:async';
import 'dart:io' show SocketException;

import 'package:supabase_flutter/supabase_flutter.dart';

/// 로그인한 계정. [email]은 화면에만 보여요(Claude API에는 보내지 않아요).
class Account {
  const Account({required this.id, this.email});
  final String id;
  final String? email;

  @override
  bool operator ==(Object other) => other is Account && other.id == id && other.email == email;

  @override
  int get hashCode => Object.hash(id, email);
}

/// 로그인 · 계정 삭제가 안 된 까닭. 화면에 보여 줄 말을 같이 가져요.
enum AccountProblem {
  badEmail('이메일 주소를 다시 확인해 주세요'),
  badCode('코드가 맞지 않거나 시간이 지났어요. 새 코드를 받아 주세요'),
  tooMany('잠시 뒤에 다시 해 주세요. 코드를 너무 자주 보냈어요'),
  offline('인터넷에 연결되지 않았어요'),
  failed('지금은 할 수 없어요. 잠시 뒤에 다시 해 주세요');

  const AccountProblem(this.message);
  final String message;
}

class AccountException implements Exception {
  const AccountException(this.problem);
  final AccountProblem problem;

  @override
  String toString() => 'AccountException(${problem.name})';
}

/// 계정(이메일 6자리 코드 로그인). 서버 주소가 없는 빌드에는 없어요(앱은 1차처럼 폰 안에서만 돌아요).
abstract interface class AccountService {
  /// 로그인한 계정. 없으면 null.
  Account? get current;

  /// 로그인 · 로그아웃할 때마다.
  Stream<Account?> get changes;

  /// [email]로 6자리 코드를 보내요. 처음이면 계정을 만들어요.
  Future<void> sendCode(String email);

  /// 메일로 받은 코드로 로그인해요.
  Future<void> verifyCode(String email, String code);

  /// 이 폰에서만 로그아웃해요. 폰의 기록은 그대로예요.
  Future<void> signOut();

  /// 서버의 계정과 기록을 지우고 로그아웃해요(delete-account 함수). 폰의 기록은 그대로예요.
  Future<void> deleteAccount();
}

/// Supabase Auth로 하는 [AccountService].
class SupabaseAccountService implements AccountService {
  SupabaseAccountService(this._client);
  final SupabaseClient _client;

  static Account? _of(User? u) => u == null ? null : Account(id: u.id, email: u.email);

  @override
  Account? get current => _of(_client.auth.currentUser);

  @override
  Stream<Account?> get changes => _client.auth.onAuthStateChange.map((s) => _of(s.session?.user)).distinct();

  @override
  Future<void> sendCode(String email) =>
      _guard(() => _client.auth.signInWithOtp(email: email.trim(), shouldCreateUser: true));

  @override
  Future<void> verifyCode(String email, String code) =>
      _guard(() => _client.auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.email));

  @override
  Future<void> signOut() => _guard(() => _client.auth.signOut(scope: SignOutScope.local));

  @override
  Future<void> deleteAccount() => _guard(() async {
    await _client.functions.invoke('delete-account');
    // 서버에서 계정이 지워져서 이 폰의 로그인만 지워요.
    await _client.auth.signOut(scope: SignOutScope.local);
  });

  Future<void> _guard(Future<void> Function() run) async {
    try {
      await run();
    } on AuthRetryableFetchException {
      throw const AccountException(AccountProblem.offline);
    } on AuthException catch (e) {
      throw AccountException(_problemOf(e));
    } on FunctionsFetchException {
      throw const AccountException(AccountProblem.offline);
    } on FunctionException {
      throw const AccountException(AccountProblem.failed);
    } on SocketException {
      throw const AccountException(AccountProblem.offline);
    } on TimeoutException {
      throw const AccountException(AccountProblem.offline);
    }
  }

  static AccountProblem _problemOf(AuthException e) {
    final code = e.code ?? '';
    if (e.statusCode == '429' || code.contains('rate_limit')) return AccountProblem.tooMany;
    if (code == 'otp_expired' || code.contains('otp')) return AccountProblem.badCode;
    if (code == 'validation_failed' || code.contains('email')) return AccountProblem.badEmail;
    return AccountProblem.failed;
  }
}
