/// 컨디션 점수로 오늘 하루 목표를 바꾸자고 할지(개발 준비서의 컨디션 점수 초안 3번).
///
/// 80점 이상이면 30분 늘리고, 50점 미만이면 30분 줄이자고 해요. 바꾸기 전에 항상 물어봐요.
enum GoalNudge {
  up(goalNudgeMinutes),
  down(-goalNudgeMinutes);

  const GoalNudge(this.minutes);

  /// 하루 목표에 더할 분(줄이면 음수).
  final int minutes;
}

const goalNudgeMinutes = 30;
const goalNudgeUpFrom = 80;
const goalNudgeDownBelow = 50;

/// 점수가 없거나(기준 만드는 중) 50~79점이면 null.
GoalNudge? goalNudgeFor(int? score) {
  if (score == null) return null;
  if (score >= goalNudgeUpFrom) return GoalNudge.up;
  if (score < goalNudgeDownBelow) return GoalNudge.down;
  return null;
}
