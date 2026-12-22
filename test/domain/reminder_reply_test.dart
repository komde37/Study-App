import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/domain/reminder_reply.dart';

/// 알림 "연기"에 카톡 답장처럼 적은 말을 읽어요.
///
/// 기준: 2026-12-02 수요일 15:55.
void main() {
  final now = DateTime(2026, 12, 2, 15, 55);
  final wed = DateTime(2026, 12, 2);
  final thu = DateTime(2026, 12, 3);
  ReminderReply read(String text) => parseReminderReply(text, now: now);

  test('빈 답과 "연기 · 미뤄 · 나중에"는 버튼 연기와 같아요(다음 날 빈 시간)', () {
    for (final t in ['', '  ', '연기', '연기!', '미뤄', '미뤄줘', '나중에', '다음에']) {
      expect(read(t), const ReplyNextDay(), reason: t);
    }
  });

  test('"시작"과 "완료"는 버튼과 같아요', () {
    for (final t in ['시작', '시작할게', '시작할게요', '지금 할게', '지금']) {
      expect(read(t), const ReplyStart(), reason: t);
    }
    for (final t in ['완료', '완료했어', '끝', '끝냈어요', '다 했어', '다했어', '했어', '했음']) {
      expect(read(t), const ReplyDone(), reason: t);
    }
    // "못 했어"는 완료가 아니에요.
    expect(read('못 했어'), const ReplyUnknown());
  });

  test('"30분 뒤 · 1시간 후 · 한 시간 반 뒤"는 지금부터 그만큼 뒤로', () {
    expect(read('30분 뒤'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16, 25)));
    expect(read('30분'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16, 25)));
    expect(read('1시간 후'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16, 55)));
    expect(read('한 시간 반 뒤'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 17, 25)));
    expect(read('1시간 30분 있다가'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 17, 25)));
    expect(read('연기 20분'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16, 15)));
    // 자정을 넘기면 다음 날이에요.
    expect(read('9시간 뒤'), ReplyMove(day: thu, start: DateTime(2026, 12, 3, 0, 55)));
    // "4시 30분"은 시각이지 30분 뒤가 아니에요.
    expect(read('4시 30분'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16, 30)));
  });

  test('시각만 적으면 오늘 그 시각, 지났으면 저녁(12시간 뒤) 또는 다음 날', () {
    expect(read('4시'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16)));
    expect(read('오후 5시 반'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 17, 30)));
    expect(read('17:30'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 17, 30)));
    expect(read('5시에'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 17)));
    // 오전·오후 없이 8시: 아침 8시는 지났으니 저녁 8시.
    expect(read('8시'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 20)));
    // "오전 9시"는 오늘 지났으니 내일 오전 9시.
    expect(read('오전 9시'), ReplyMove(day: thu, start: DateTime(2026, 12, 3, 9)));
    // 15시는 지났고 저녁으로 바꿀 수도 없으니 내일 15시.
    expect(read('15:00'), ReplyMove(day: thu, start: DateTime(2026, 12, 3, 15)));
  });

  test('날을 적으면 그 날로(시각까지 적으면 그 시각, 날만 적으면 원래 시각 근처 빈 시간)', () {
    expect(read('내일 9시'), ReplyMove(day: thu, start: DateTime(2026, 12, 3, 9)));
    expect(read('내일'), ReplyMove(day: thu));
    expect(read('내일로 미뤄줘'), ReplyMove(day: thu));
    expect(read('금요일'), ReplyMove(day: DateTime(2026, 12, 4)));
    expect(read('금요일 오전 10시'), ReplyMove(day: DateTime(2026, 12, 4), start: DateTime(2026, 12, 4, 10)));
    expect(read('다음 주 월요일'), ReplyMove(day: DateTime(2026, 12, 7)));
    expect(read('다음 주'), ReplyMove(day: DateTime(2026, 12, 7)));
  });

  test('"10분만 · 1시간만 미뤄줘"처럼 "만"을 붙여도 그만큼 뒤로', () {
    expect(read('10분만'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16, 5)));
    expect(read('1시간만 미뤄줘'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16, 55)));
  });

  test('"12월 5일 · 12/5"처럼 날짜를 적어도 그 날로(지난 날짜면 내년)', () {
    final sat = DateTime(2026, 12, 5);
    expect(read('12월 5일'), ReplyMove(day: sat));
    expect(read('12/5'), ReplyMove(day: sat));
    expect(read('12월 5일 오후 2시'), ReplyMove(day: sat, start: DateTime(2026, 12, 5, 14)));
    expect(read('12/5 9시'), ReplyMove(day: sat, start: DateTime(2026, 12, 5, 9)));
    expect(read('1월 3일로 미뤄줘'), ReplyMove(day: DateTime(2027, 1, 3)));
    // 오늘 날짜는 시각이 있어야 해요. 없는 날짜는 읽지 못해요.
    expect(read('12월 2일 8시'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 20)));
    expect(read('12월 2일'), const ReplyUnknown());
    expect(read('2월 30일'), const ReplyUnknown());
  });

  test('지난 때로는 옮기지 않아요: "오늘 3시"(15:55에)는 지났다고 답하고, "오늘 8시"는 저녁 8시', () {
    for (final t in ['오늘 3시', '오늘 오전 9시', '12월 2일 3시', '이번 주 월요일']) {
      expect(read(t), const ReplyPast(), reason: t);
    }
    expect(read('오늘 8시'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 20)));
    expect(read('0분 뒤'), const ReplyUnknown());
    // 날을 정하지 않은 말이라 어느 날로 옮길지 몰라요(지난 월요일로 보내지 않아요).
    expect(read('이번 주'), const ReplyUnknown());
  });

  test('말을 다 읽지 못하면 일부만 보고 옮기지 않아요', () {
    for (final t in ['내일은 안 돼', '내일 말고 모레', '4시 말고 5시', '내일 회의 끝나고', '내일 아침', '3시 5시', '안 했어', '완료 못 했어']) {
      expect(read(t), const ReplyUnknown(), reason: t);
    }
  });

  test('날 · 시각 뒤에 흔히 붙는 말은 있어도 읽어요', () {
    expect(read('4시로'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16)));
    expect(read('4시 반으로 미뤄줘'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 16, 30)));
    expect(read('17:30으로'), ReplyMove(day: wed, start: DateTime(2026, 12, 2, 17, 30)));
    expect(read('금요일에 할게'), ReplyMove(day: DateTime(2026, 12, 4)));
    expect(read('내일 9시에 할게요'), ReplyMove(day: thu, start: DateTime(2026, 12, 3, 9)));
  });

  test('"하루 뒤 · 3일 뒤 · 일주일 뒤 · 내일모레"는 그 날로', () {
    expect(read('하루 뒤'), ReplyMove(day: thu));
    expect(read('하루만 미뤄줘'), ReplyMove(day: thu));
    expect(read('이틀 뒤'), ReplyMove(day: DateTime(2026, 12, 4)));
    expect(read('3일 후에'), ReplyMove(day: DateTime(2026, 12, 5)));
    expect(read('일주일 뒤로'), ReplyMove(day: DateTime(2026, 12, 9)));
    expect(read('내일모레'), ReplyMove(day: DateTime(2026, 12, 4)));
  });

  test('시작 · 완료를 흔히 적는 다른 말', () {
    expect(read('시작해'), const ReplyStart());
    expect(read('시작하자'), const ReplyStart());
    expect(read('다 끝냈어'), const ReplyDone());
  });

  test('읽지 못하는 답', () {
    for (final t in ['뭐라고', '저녁에', 'ㅋㅋ', '보고서 먼저']) {
      expect(read(t), const ReplyUnknown(), reason: t);
    }
  });
}
