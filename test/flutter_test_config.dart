import 'dart:async';

import 'package:study_planner/design/motion.dart';

/// 모든 테스트 전에 한 번 불려요.
/// 계속 도는 장식 애니메이션(링 위 숫자)은 끄고 테스트해요. 끝나지 않는 애니메이션이 있으면
/// "애니메이션이 끝날 때까지 기다리기"(pumpAndSettle)가 끝나지 않아요.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  Ambient.enabled = false;
  await testMain();
}
