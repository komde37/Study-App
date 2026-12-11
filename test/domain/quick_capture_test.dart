import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/domain/quick_capture.dart';

/// 빠른 기록 한 줄 읽기. 기준: 2026-12-02 수요일.
void main() {
  final wed = DateTime(2026, 12, 2, 9, 30);
  DateTime d(int day, [int h = 0, int m = 0]) => DateTime(2026, 12, day, h, m);
  Capture p(String line, {List<(String, String)> subjects = const []}) =>
      parseCapture(line, today: wed, subjects: subjects);

  test('아무것도 없으면 오늘, 내용 그대로', () {
    expect(p('  기출 2회독 '), Capture(text: '기출 2회독', day: d(2)));
  });

  test('맨 앞 기호로 종류를 정해요', () {
    expect(p('• 단어').kind, CaptureKind.task);
    expect(p('* 단어').kind, CaptureKind.task);
    expect(p('○ 스터디').kind, CaptureKind.event);
    expect(p('@스터디').kind, CaptureKind.event);
    expect(p('- 오답 이유부터').kind, CaptureKind.note);
    expect(p('– 오답 이유부터').kind, CaptureKind.note);
    expect(p('! 아침이 잘 됨').kind, CaptureKind.idea);
    expect(p('! 아침이 잘 됨').text, '아침이 잘 됨');
    // 가운데의 기호는 그대로예요.
    expect(p('3-1 단원').kind, isNull);
  });

  test('오늘 · 내일 · 모레', () {
    expect(p('내일 판례 정리').day, d(3));
    expect(p('내일 판례 정리').text, '판례 정리');
    expect(p('모레 모의고사').day, d(4));
    expect(p('오늘 단어').day, d(2));
    // 낱말 안의 "내일"은 날짜가 아니에요.
    expect(p('내일배움카드 신청').day, d(2));
  });

  test('요일: 이번 주 그 요일(오늘이면 오늘), "다음 주"면 다음 주', () {
    expect(p('금요일 모의고사').day, d(4));
    expect(p('수요일 단어').day, d(2));
    expect(p('월요일 학원').day, d(7));
    expect(p('다음 주 수요일 면접').day, d(9));
    expect(p('다음주 월요일 면접').day, d(7));
    expect(p('다음 주 수요일 면접').text, '면접');
    // "이번 주"를 붙이면 이번 주 그 요일이에요(지난 요일이어도). 그 말은 제목에서 빠져요.
    expect((p('이번 주 금요일 3시 회의').day, p('이번 주 금요일 3시 회의').text), (d(4), '회의'));
    expect(p('이번주 월요일 회고 정리').day, DateTime(2026, 11, 30));
  });

  test('시각: 오전·오후 없이 1~6시는 오후, "반"은 30분, "에"는 빼요', () {
    expect(p('3시에 학원'), Capture(text: '학원', day: d(2), start: d(2, 15)));
    expect(p('9시 단어').start, d(2, 9));
    expect(p('12시 점심').start, d(2, 12));
    expect(p('오후 7시 반 스터디').start, d(2, 19, 30));
    expect(p('저녁 8시 복습').start, d(2, 20));
    expect(p('오전 6시 기상').start, d(2, 6));
    expect(p('아침 7시 20분 단어').start, d(2, 7, 20));
    expect(p('15:30 판례').start, d(2, 15, 30));
    expect(p('내일 9:05 출발').start, d(3, 9, 5));
    // "까지"도 제목에서 빼요(시각은 그대로).
    expect(p('내일 3시까지 보고서 제출'), Capture(text: '보고서 제출', day: d(3), start: d(3, 15)));
    // "쯤 · 경 · 부터"(와 "쯤에")도 빼요.
    expect(p('3시쯤 전화'), Capture(text: '전화', day: d(2), start: d(2, 15)));
    expect(p('3시경 도착').text, '도착');
    expect(p('내일 3시쯤에 전화'), Capture(text: '전화', day: d(3), start: d(3, 15)));
    expect(p('7시 반쯤 저녁').text, '저녁');
    expect(p('15:30쯤 회의').text, '회의');
    expect(p('3시부터 회의'), Capture(text: '회의', day: d(2), start: d(2, 15)));
  });

  test('새벽은 오전이고, 밤 12시 · 밤 1~5시는 그 날 밤을 넘긴 시각(다음 날)이에요', () {
    expect(p('새벽 5시 기상'), Capture(text: '기상', day: d(2), start: d(2, 5)));
    expect(p('새벽 6시 반 운동').start, d(2, 6, 30));
    expect(p('새벽 12시 30분 출발').start, d(2, 0, 30));
    expect(p('밤 10시 산책').start, d(2, 22));
    expect(p('밤 12시 일기 쓰기'), Capture(text: '일기 쓰기', day: d(3), start: d(3)));
    expect(p('밤 1시 마감'), Capture(text: '마감', day: d(3), start: d(3, 1)));
    expect(p('내일 밤 12시까지 신청'), Capture(text: '신청', day: d(4), start: d(4)));
    // 범위는 시작한 날의 일이고, 끝만 다음 날로 넘어가요.
    expect(p('밤 11시~1시 야간 작업'), Capture(text: '야간 작업', day: d(2), start: d(2, 23), end: d(3, 1)));
    // 낮 12시 · 오후 12시는 정오, 오전 12시는 0시예요.
    expect(p('낮 12시 점심').start, d(2, 12));
    expect(p('오후 12시 점심').start, d(2, 12));
    expect(p('오전 12시 정리').start, d(2));
  });

  test('범위: 끝이 시작보다 이르면 오후로 봐요', () {
    final c = p('○ 3시~5시 학원');
    expect((c.kind, c.start, c.end, c.text), (CaptureKind.event, d(2, 15), d(2, 17), '학원'));
    expect(p('11시~1시 스터디').end, d(2, 13));
    expect(p('10시-12시 독서실').end, d(2, 12));
    expect(p('15:00-17:30 학원').end, d(2, 17, 30));
    final k = p('내일 오후 2시부터 4시까지 과외');
    expect((k.day, k.start, k.end, k.text), (d(3), d(3, 14), d(3, 16), '과외'));
  });

  test('"1시간"처럼 걸리는 시간은 시각으로 읽지 않아요', () {
    expect(p('1시간 운동'), Capture(text: '1시간 운동', day: d(2)));
    expect(p('하루 2시간 독서'), Capture(text: '하루 2시간 독서', day: d(2)));
    expect(p('내일 3시 1시간 회의'), Capture(text: '1시간 회의', day: d(3), start: d(3, 15)));
    expect(p('2시간 뒤 4시 회의'), Capture(text: '2시간 뒤 회의', day: d(2), start: d(2, 16)));
  });

  test('말이 안 되는 시각은 읽지 않아요', () {
    expect(p('25시 드라마').start, isNull);
    expect(p('25시 드라마').text, '25시 드라마');
    expect(p('9:75 오타').start, isNull);
  });

  test('분류 이름이 있으면 그 분류', () {
    const subjects = [('law', '행정법'), ('eng', '영어')];
    expect(p('행정법 기출 2회독', subjects: subjects).subjectId, 'law');
    expect(p('내일 영어 단어', subjects: subjects).subjectId, 'eng');
    expect(p('국어 문법', subjects: subjects).subjectId, isNull);
    // 이름이 겹치면 가장 길게 맞는 분류예요(목록 순서와 상관없이).
    const overlap = [('eng', '영어'), ('talk', '영어회화')];
    expect(p('영어회화 숙제', subjects: overlap).subjectId, 'talk');
    expect(p('영어 단어', subjects: overlap).subjectId, 'eng');
  });

  test('"이번 주 · 다음 주"만 적으면 그 주의 날짜 없는 할 일이에요(그 주 월요일에 묶어요)', () {
    final a = p('이번 주 장보기');
    expect((a.week, a.day, a.text, a.start), (true, DateTime(2026, 11, 30), '장보기', null));
    final b = p('다음주 보고서 초안');
    expect((b.week, b.day, b.text), (true, DateTime(2026, 12, 7), '보고서 초안'));
    // 요일 · 날짜를 함께 적으면 그날이에요.
    final c = p('다음 주 금요일 보고서');
    expect((c.week, c.day, c.text), (false, DateTime(2026, 12, 11), '보고서'));
    expect(p('내일 이번 주 마감 확인').week, isFalse);
    // 이번 주 할 일은 시각을 읽지 않아요(날을 정하지 않은 일이라서).
    final t = p('이번 주 3시 회의 자료');
    expect((t.week, t.start, t.text), (true, null, '3시 회의 자료'));
    // 낱말 속의 "주"는 건드리지 않아요.
    expect(p('이번주말 대청소').week, isFalse);
  });

  test('날 말 뒤의 조사("에", "까지", "은 · 는")도 날로 읽고 제목에서 빼요', () {
    expect(p('금요일에 회의'), Capture(text: '회의', day: d(4)));
    expect(p('내일까지 과제 내기'), Capture(text: '과제 내기', day: d(3)));
    expect(p('오늘은 일찍 자기'), Capture(text: '일찍 자기', day: d(2)));
    expect(p('다음 주 월요일에 3시 면접'), Capture(text: '면접', day: d(7), start: d(7, 15)));
    final a = p('이번 주에 장보기');
    expect((a.week, a.day, a.text), (true, DateTime(2026, 11, 30), '장보기'));
    final b = p('다음주는 보고서 초안');
    expect((b.week, b.day, b.text), (true, DateTime(2026, 12, 7), '보고서 초안'));
    // 다른 말이 붙은 낱말은 그대로예요.
    expect(p('내일의 할 일 정리'), Capture(text: '내일의 할 일 정리', day: d(2)));
    expect(p('일요일마다 대청소').day, d(2));
    expect(p('이번 주말에 대청소').week, isFalse);
    // 날을 정하지 않은 주는 할 일에만 있어요. 일정 · 메모 · 생각이면 그 말은 제목에 남고 기준 날에 적어요.
    expect(p('○ 이번 주 회식'), Capture(text: '이번 주 회식', day: d(2), kind: CaptureKind.event));
    expect(p('- 다음 주 목표 정리').week, isFalse);
    expect(
      parseCapture('이번 주 목표 정리', today: wed, defaultKind: CaptureKind.note),
      Capture(text: '이번 주 목표 정리', day: d(2)),
    );
    // 요일이 있으면 종류와 상관없이 그날이에요.
    expect(p('○ 다음 주 금요일 회식').day, d(11));
    // "이번 주는 · 다음 주에" 뒤에 요일이 오면 그 주의 그 요일이고, 앞말도 제목에서 빠져요.
    expect(p('이번 주는 금요일에 회의'), Capture(text: '회의', day: d(4)));
    expect(p('다음 주에 수요일 면접'), Capture(text: '면접', day: d(9)));
  });
}
