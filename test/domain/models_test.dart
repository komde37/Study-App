import 'package:flutter_test/flutter_test.dart';
import 'package:study_planner/domain/models.dart';

void main() {
  test('시험 이름을 비워 두면 화면에는 "시험"으로 보여요', () {
    expect(ExamInfo(name: '', date: DateTime(2027, 3, 20)).label, '다가오는 날');
    expect(ExamInfo(name: '   ', date: DateTime(2027, 3, 20)).label, '다가오는 날');
    expect(ExamInfo(name: ' 9급 공무원 ', date: DateTime(2027, 3, 20)).label, '9급 공무원');
  });
}
