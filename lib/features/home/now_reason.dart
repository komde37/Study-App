import 'dart:math' as math;

import '../../domain/format.dart';
import '../../domain/models.dart';
import 'home_state.dart';

/// "지금 할 일" 아래 이유 한 줄(개발 준비서 "AI 이유 문구").
///
/// 할 일은 늘 코드가 골라요([HomeViewData.nowTask]). 이유 줄의 기본은 폰 안에서 만드는 문장 틀이에요.
/// 무료이고 횟수 제한이 없어요. 고르는 규칙과 같은 사실만 말해요.
/// "AI로 쓰기"를 누르면 [reasonInput]을 서버(now-reason)로 보내 Claude가 쓴 한 문장으로 바꿔요.

/// 문장 틀. 지금 할 일을 고른 규칙(집중 시간대 → 목표 대비 덜 한 분류, 아니면 가장 가까운 시각)대로 말해요.
String templateReason(HomeViewData data, StudyTask task) {
  final now = data.now;
  final focus = data.focus;
  if (focus != null && focus.containsHour(now.hour)) {
    // 분류 이름 뒤에 조사를 붙이지 않게 써요(받침에 따라 은/는이 달라져서요). focus.label은 늘 "…시"로 끝나요.
    final subject = data.subjectOrNull(task.subjectId);
    if (subject == null || data.todayGoalOf(subject) <= 0) return '집중이 잘 되는 ${focus.label}예요';
    final percent = (data.progressOf(task.subjectId) * 100).round();
    return '집중이 잘 되는 ${focus.label}예요. 오늘 ${subject.name} 목표의 $percent%를 했어요';
  }
  final start = task.start;
  if (start == null) return '시각을 정한 남은 할 일이 없어서, 시간 없이 적은 할 일부터예요';
  final at = Fmt.time(start);
  if (start.isAfter(now)) return '$at에 시작하는 가장 가까운 할 일이에요';
  if (!start.isBefore(now.subtract(const Duration(minutes: 30)))) return '$at에 시작하기로 한 할 일이에요';
  return '$at에 하려던 할 일이 아직 남았어요';
}

/// 받은 AI 문장을 쓸 수 있는 할 일인지 가리는 열쇠. 제목이나 시각이 바뀌면 다시 써야 해요.
String reasonKey(StudyTask task) => '${task.id}|${task.title}|${task.start?.millisecondsSinceEpoch ?? ''}';

/// 서버(now-reason)로 보내는 값. 서버의 `ReasonInput`과 같은 모양이고, 서버 검사 범위 안으로 맞춰요.
///
/// 보내는 것: 지금 시각·요일, 지금 할 일(분류, 제목, 시작 시각), 분류별 오늘 집중한 분과 목표 분, 집중 시간대,
/// 다가오는 날까지 남은 날, 다음 일정까지 남은 분.
/// 보내지 않는 것: 건강 기록과 컨디션 점수, 캘린더 일정 제목, 다가오는 날 이름, 메모·생각·회고, 계정 정보.
/// 칸 이름은 서버와 맞추려고 예전 그대로예요(subject = 분류, examDaysLeft = 다가오는 날까지 남은 날).
Map<String, Object?> reasonInput(HomeViewData data, StudyTask task) {
  final now = data.now;
  final focus = data.focus;
  final exam = data.exam;
  final start = task.start;
  return {
    'now': Fmt.time(now),
    'weekday': Fmt.weekdayShort(now),
    'task': {
      'subject': _clip(data.subjectOrNull(task.subjectId)?.name, 20, empty: '분류 없음'),
      'title': _clip(task.title, 60),
      'start': start == null ? null : Fmt.time(start),
    },
    'subjects': [
      for (final s in data.subjects.take(20))
        {
          'name': _clip(s.name, 20),
          'doneMin': (data.studiedMinutes[s.id] ?? 0).clamp(0, 1440),
          'goalMin': data.todayGoalOf(s).clamp(0, 1440),
        },
    ],
    'focus': focus == null
        ? null
        : {'start': _hour(focus.startHour), 'end': _hour(focus.endHour), 'inside': focus.containsHour(now.hour)},
    'examDaysLeft': exam == null ? null : _daysBetween(data.today, exam.date).clamp(0, 3650),
    'nextEventMin': _nextEventMinutes(data),
  };
}

/// 오늘 지금 뒤에 시작하는 가장 가까운 일정(휴대폰 캘린더 · 앱 일정)까지 남은 분. 없으면 null. 제목은 보내지 않아요.
int? _nextEventMinutes(HomeViewData data) {
  final now = data.now;
  final end = DateTime(now.year, now.month, now.day + 1);
  int? best;
  for (final e in data.events) {
    if (e.allDay || !e.start.isAfter(now) || !e.start.isBefore(end)) continue;
    final m = e.start.difference(now).inMinutes;
    best = best == null ? m : math.min(best, m);
  }
  return best?.clamp(0, 1440);
}

int _daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// 'HH:00'. 24시(하루 끝)는 서버가 받는 가장 늦은 23:59로.
String _hour(int h) => h >= 24 ? '23:59' : '${h.clamp(0, 23).toString().padLeft(2, '0')}:00';

/// 줄바꿈 같은 제어 문자를 빼고 [max]글자로 자른 글. 비면 [empty](서버는 빈 글을 받지 않아요).
String _clip(String? s, int max, {String empty = '이름 없음'}) {
  final clean = (s ?? '').replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), ' ').trim();
  if (clean.isEmpty) return empty;
  final chars = clean.runes.toList();
  return chars.length <= max ? clean : String.fromCharCodes(chars.take(max)).trim();
}
