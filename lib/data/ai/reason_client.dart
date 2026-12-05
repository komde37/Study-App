import 'dart:async';
import 'dart:io' show SocketException;

import 'package:supabase_flutter/supabase_flutter.dart';

/// 오늘 AI 횟수(계정마다, 한국 시각 하루).
class ReasonQuota {
  const ReasonQuota({required this.limit, required this.remaining});
  final int limit;
  final int remaining;

  @override
  bool operator ==(Object other) => other is ReasonQuota && other.limit == limit && other.remaining == remaining;

  @override
  int get hashCode => Object.hash(limit, remaining);
}

/// "AI로 쓰기"의 결과.
sealed class ReasonResult {
  const ReasonResult();
}

/// 문장을 받았어요(횟수 1번 씀).
final class ReasonWritten extends ReasonResult {
  const ReasonWritten(this.text, this.quota);
  final String text;
  final ReasonQuota quota;
}

/// 오늘 횟수를 다 썼어요.
final class ReasonOutOfQuota extends ReasonResult {
  const ReasonOutOfQuota(this.quota);
  final ReasonQuota quota;
}

/// 못 받았어요. 서버가 횟수를 돌려줘서 문장 틀이 그대로 보여요.
final class ReasonFailed extends ReasonResult {
  const ReasonFailed(this.why);
  final ReasonFailure why;
}

enum ReasonFailure {
  offline('인터넷에 연결되지 않았어요'),
  signedOut('다시 로그인해 주세요'),
  failed('지금은 AI 문장을 받지 못했어요. 횟수는 그대로예요');

  const ReasonFailure(this.message);
  final String message;
}

/// 서버 함수 now-reason. 로그인한 계정으로만 불러요.
abstract interface class ReasonClient {
  /// 오늘 남은 횟수(횟수를 쓰지 않아요). 모르면 null.
  Future<ReasonQuota?> quota();

  /// [input]으로 이유 한 문장을 받아요.
  Future<ReasonResult> write(Map<String, Object?> input);
}

/// Supabase Edge Function으로 부르는 [ReasonClient].
class SupabaseReasonClient implements ReasonClient {
  SupabaseReasonClient(this._client);
  final SupabaseClient _client;

  static const _function = 'now-reason';

  @override
  Future<ReasonQuota?> quota() async {
    try {
      final r = await _client.functions.invoke(_function, body: const {'status': true});
      return _quotaOf(r.data);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ReasonResult> write(Map<String, Object?> input) async {
    try {
      final r = await _client.functions.invoke(_function, body: {'input': input});
      final data = r.data;
      final text = data is Map ? data['reason'] : null;
      final quota = _quotaOf(data);
      if (text is String && text.trim().isNotEmpty && quota != null) return ReasonWritten(text.trim(), quota);
      return const ReasonFailed(ReasonFailure.failed);
    } on FunctionsFetchException {
      return const ReasonFailed(ReasonFailure.offline);
    } on FunctionException catch (e) {
      if (e.status == 429) {
        final quota = _quotaOf(e.details);
        return ReasonOutOfQuota(quota ?? const ReasonQuota(limit: 3, remaining: 0));
      }
      if (e.status == 401) return const ReasonFailed(ReasonFailure.signedOut);
      return const ReasonFailed(ReasonFailure.failed);
    } on SocketException {
      return const ReasonFailed(ReasonFailure.offline);
    } on TimeoutException {
      return const ReasonFailed(ReasonFailure.offline);
    }
  }

  static ReasonQuota? _quotaOf(Object? data) {
    if (data is! Map) return null;
    final limit = data['limit'];
    final remaining = data['remaining'];
    if (limit is! int || remaining is! int) return null;
    return ReasonQuota(limit: limit, remaining: remaining);
  }
}
