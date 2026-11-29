import 'package:suheom_planner/data/health_gateway.dart';
import 'package:suheom_planner/domain/health_summary.dart';

/// 화면 테스트용 가짜 건강앱. 기본은 "이 기기에서 쓸 수 없음"이라 홈이 예시 값을 써요.
class FakeHealthGateway implements HealthGateway {
  FakeHealthGateway({this.status = HealthAccess.unavailable, this.records = const []});

  HealthAccess status;
  List<HealthRecord> records;
  int connectCalls = 0;

  @override
  Future<HealthAccess> access({required bool askedBefore}) async => status;

  @override
  Future<bool> connect() async {
    connectCalls++;
    status = HealthAccess.connected;
    return true;
  }

  @override
  Future<void> install() async {}

  @override
  Future<List<HealthRecord>> read(DateTime from, DateTime to) async => records;
}
