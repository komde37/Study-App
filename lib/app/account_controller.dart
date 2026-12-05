import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../data/account/account_service.dart';
import '../data/ai/reason_client.dart';
import '../data/study/study_repository.dart';
import '../data/sync/sync_engine.dart';
import '../data/sync/sync_keys.dart';
import '../domain/models.dart';
import '../features/home/now_reason.dart';

/// 계정(로그인 · 동기화)과 "AI로 쓰기". 서버 주소가 있는 빌드에서만 있어요.
///
/// - 로그인하면, 그리고 이 폰에서 무언가 고칠 때마다, 앱을 다시 열 때마다 공부 기록을 서버와 맞춰요.
///   건강 기록은 서버로 가지 않아요.
/// - AI 문장은 처음 한 번 동의를 받고, 하루 횟수(서버가 셈) 안에서 써요. 받은 문장은 그 할 일이 바뀔 때까지 폰에 둬요.
class AccountController extends ChangeNotifier {
  AccountController({
    required this.service,
    required this.study,
    required this.sync,
    required this.reasons,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;

  final AccountService service;
  final StudyRepository study;

  /// 계정 [userId]로 공부 기록을 맞춰요(실제는 [SyncEngine.sync]).
  final Future<SyncResult> Function(String userId) sync;
  final ReasonClient reasons;
  final DateTime Function() clock;

  /// 서버에서 받은 기록이 있으면 불러요(화면을 다시 읽어요).
  Future<void> Function()? onPulled;

  /// 이 폰에만 두는 설정(서버로 올리지 않아요, [SyncKeys.isSyncedSetting]).
  static const consentKey = 'ai.consent';
  static const reasonSettingKey = 'ai.reason';

  Account? _account;
  StreamSubscription<Account?>? _sub;
  bool _started = false;

  Account? get account => _account;
  bool get signedIn => _account != null;

  // 동기화

  bool _syncing = false;
  bool _syncAgain = false;
  bool _syncFailed = false;
  DateTime? _lastSync;

  bool get syncing => _syncing;

  /// 마지막 동기화가 실패했어요(인터넷 등). 다음에 고치거나 앱을 열 때 다시 해요.
  bool get syncFailed => _syncFailed;
  DateTime? get lastSync => _lastSync;

  // AI

  bool _consent = false;
  ReasonQuota? _quota;
  String? _quotaDay;
  bool _writing = false;
  ({String key, String text})? _reason;

  bool get aiConsent => _consent;

  /// 오늘 남은 AI 횟수. 아직 모르면 null.
  ReasonQuota? get quota => _quota;
  bool get writing => _writing;

  /// 앱을 열 때 한 번. 로그인 상태와 폰에 둔 동의 · 문장을 읽어요.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _account = service.current;
    _sub = service.changes.listen(_onAccount);
    _consent = await study.setting(consentKey) == '1';
    final last = await study.setting(SyncKeys.last);
    _lastSync = last == null ? null : DateTime.tryParse(last)?.toLocal();
    _reason = _decodeReason(await study.setting(reasonSettingKey));
    notifyListeners();
    if (signedIn) unawaited(requestSync());
  }

  void _onAccount(Account? a) {
    if (a == _account) return;
    _account = a;
    _quota = null;
    _quotaDay = null;
    notifyListeners();
    if (a != null) {
      unawaited(requestSync());
      unawaited(loadQuota());
    }
  }

  // 로그인

  Future<void> sendCode(String email) => service.sendCode(email);

  /// 코드를 확인하고 바로 한 번 맞춰요(다른 폰의 기록을 받아 와요).
  Future<void> verifyCode(String email, String code) async {
    await service.verifyCode(email, code);
    // 로그인 알림(changes)이 먼저 와서 이미 맞추기 시작했으면 그걸 기다려요(두 번 돌리지 않아요).
    _onAccount(service.current);
    await (_syncRun ?? requestSync());
  }

  Future<void> signOut() async {
    await service.signOut();
    _account = null;
    _quota = null;
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    await service.deleteAccount();
    _account = null;
    _quota = null;
    notifyListeners();
  }

  Future<void>? _syncRun;

  /// 공부 기록을 서버와 맞춰요. 이미 맞추는 중이면 끝난 뒤 한 번 더 하고, 그것까지 끝나면 완료돼요.
  /// 로그인하지 않았으면 아무것도 안 해요.
  Future<void> requestSync() {
    final running = _syncRun;
    if (running != null) {
      _syncAgain = true;
      return running;
    }
    return _syncRun = _syncLoop().whenComplete(() => _syncRun = null);
  }

  Future<void> _syncLoop() async {
    _syncing = true;
    notifyListeners();
    try {
      do {
        _syncAgain = false;
        final user = _account;
        if (user == null) break;
        try {
          final result = await sync(user.id);
          _syncFailed = false;
          _lastSync = clock();
          if (result.pulled > 0) await onPulled?.call();
        } catch (e) {
          debugPrint('동기화하지 못했어요: $e');
          _syncFailed = true;
        }
      } while (_syncAgain);
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  // AI 이유 문장

  Future<void> setAiConsent(bool on) async {
    _consent = on;
    notifyListeners();
    await study.setSetting(consentKey, on ? '1' : '0');
  }

  /// 오늘 남은 횟수를 하루 한 번 물어봐요(횟수를 쓰지 않아요).
  Future<void> loadQuota() async {
    if (!signedIn) return;
    final day = _dayKey(clock());
    if (_quotaDay == day) return;
    _quotaDay = day;
    final who = _account;
    final q = await reasons.quota();
    if (_account != who) return; // 기다리는 사이 로그아웃했거나 다른 계정이 됐어요.
    if (q != null) {
      _quota = q;
      notifyListeners();
    } else {
      _quotaDay = null;
    }
  }

  /// [task]에 받아 둔 AI 문장. 할 일의 제목이나 시각이 바뀌었으면 null(문장 틀로 돌아가요).
  String? aiReasonFor(StudyTask task) {
    final r = _reason;
    return r != null && r.key == reasonKey(task) ? r.text : null;
  }

  /// "AI로 쓰기". 로그인과 동의는 화면에서 먼저 확인해요.
  Future<ReasonResult> writeReason(StudyTask task, Map<String, Object?> input) async {
    if (_writing) return const ReasonFailed(ReasonFailure.failed);
    _writing = true;
    notifyListeners();
    try {
      final result = await reasons.write(input);
      switch (result) {
        case ReasonWritten(:final text, :final quota):
          _reason = (key: reasonKey(task), text: text);
          _quota = quota;
          _quotaDay = _dayKey(clock());
          await study.setSetting(reasonSettingKey, jsonEncode({'key': _reason!.key, 'text': text}));
        case ReasonOutOfQuota(:final quota):
          _quota = quota;
          _quotaDay = _dayKey(clock());
        case ReasonFailed():
          break;
      }
      return result;
    } finally {
      _writing = false;
      notifyListeners();
    }
  }

  static ({String key, String text})? _decodeReason(String? raw) {
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw);
      if (m is Map && m['key'] is String && m['text'] is String) {
        return (key: m['key'] as String, text: m['text'] as String);
      }
    } catch (_) {}
    return null;
  }

  static String _dayKey(DateTime t) => '${t.year}-${t.month}-${t.day}';

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
