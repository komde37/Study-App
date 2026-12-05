// 테스트가 같이 쓰는 올바른 요청 값.
export const sample = {
  now: "14:20",
  weekday: "수",
  task: { subject: "수학", title: "미적분 기출 3회", start: "14:30" },
  subjects: [
    { name: "수학", doneMin: 40, goalMin: 120 },
    { name: "영어", doneMin: 60, goalMin: 60 },
  ],
  focus: { start: "13:00", end: "16:00", inside: true },
  examDaysLeft: 23,
  nextEventMin: 50,
};
