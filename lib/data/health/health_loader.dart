import '../../domain/condition_score.dart';
import '../../domain/health_days.dart';
import 'health_source.dart';

/// 오늘과 지난 [baselineDays]일을 건강앱에서 읽어 홈에 쓸 묶음으로 만들어요.
///
/// Health Connect는 권한을 받은 날 기준 30일 전까지 읽을 수 있어서,
/// 처음 연결한 날에도 지난 기록으로 바로 평소 기준을 만들 수 있어요.
Future<HealthSnapshot> loadHealthSnapshot(HealthSource source, DateTime now) async {
  final today = DateTime(now.year, now.month, now.day);
  final firstDay = DateTime(today.year, today.month, today.day - baselineDays);
  final samples = await source.read(sleepWindowOf(firstDay).start, now);
  final records = buildDayRecords(firstDay: firstDay, days: baselineDays + 1, samples: samples);
  return HealthSnapshot.fromRecords(records, now);
}
