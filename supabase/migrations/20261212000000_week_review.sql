-- 일정 플래너 3차: 주간 회고(한 주에 한 줄, day는 그 주 월요일, id는 'weekreview.' + 월요일).
--
-- 빠른 기록의 종류에 'weekReview'를 더해요. 앱은 모르는 종류의 기록을 건너뛰어서, 이 종류를 모르는 앱에도 탈이 없어요.

alter table public.notes drop constraint notes_kind_check;
alter table public.notes add constraint notes_kind_check
  check (kind in ('event', 'note', 'idea', 'review', 'weekReview'));
