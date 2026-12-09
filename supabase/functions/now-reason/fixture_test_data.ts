// 테스트가 같이 쓰는 올바른 요청 값.
export const sample = {
  now: "14:20",
  weekday: "수",
  task: { subject: "업무", title: "분기 보고서 초안", start: "14:30" },
  subjects: [
    { name: "업무", doneMin: 40, goalMin: 120 },
    { name: "운동", doneMin: 0, goalMin: 0 },
  ],
  focus: { start: "13:00", end: "16:00", inside: true },
  examDaysLeft: 23,
  nextEventMin: 50,
};
