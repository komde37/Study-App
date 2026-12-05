import 'dart:async';

import 'package:study_planner/data/account/account_service.dart';
import 'package:study_planner/data/ai/reason_client.dart';

/// 테스트용 계정. 코드 "123456"만 맞아요.
class FakeAccountService implements AccountService {
  FakeAccountService({Account? signedIn}) : _current = signedIn;

  Account? _current;
  final _changes = StreamController<Account?>.broadcast();
  final sentTo = <String>[];
  int deleted = 0;

  /// 다음 요청을 이 문제로 실패시켜요.
  AccountProblem? failNext;

  static const code = '123456';
  static const userId = 'user-1';

  @override
  Account? get current => _current;

  @override
  Stream<Account?> get changes => _changes.stream;

  void _maybeFail() {
    final p = failNext;
    failNext = null;
    if (p != null) throw AccountException(p);
  }

  @override
  Future<void> sendCode(String email) async {
    _maybeFail();
    if (!email.contains('@')) throw const AccountException(AccountProblem.badEmail);
    sentTo.add(email.trim());
  }

  @override
  Future<void> verifyCode(String email, String code) async {
    _maybeFail();
    if (code.trim() != FakeAccountService.code) throw const AccountException(AccountProblem.badCode);
    _set(Account(id: userId, email: email.trim()));
  }

  @override
  Future<void> signOut() async {
    _maybeFail();
    _set(null);
  }

  @override
  Future<void> deleteAccount() async {
    _maybeFail();
    deleted++;
    _set(null);
  }

  void _set(Account? a) {
    _current = a;
    _changes.add(a);
  }
}

/// 테스트용 now-reason. 하루 [limit]번까지 [text]를 줘요.
class FakeReasonClient implements ReasonClient {
  FakeReasonClient({this.limit = 3, this.text = '오후 집중 시간이라 판례를 먼저 보면 좋아요'});

  final int limit;
  String text;
  int used = 0;
  final inputs = <Map<String, Object?>>[];
  int quotaCalls = 0;

  /// true면 서버가 실패해요(횟수는 그대로).
  bool fail = false;

  ReasonQuota get _quota => ReasonQuota(limit: limit, remaining: limit - used);

  @override
  Future<ReasonQuota?> quota() async {
    quotaCalls++;
    return _quota;
  }

  @override
  Future<ReasonResult> write(Map<String, Object?> input) async {
    inputs.add(input);
    if (fail) return const ReasonFailed(ReasonFailure.failed);
    if (used >= limit) return ReasonOutOfQuota(_quota);
    used++;
    return ReasonWritten(text, _quota);
  }
}
