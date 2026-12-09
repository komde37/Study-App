-- 일정 플래너 3차: 습관(불렛저널 해빗 트래커, 주간형).
--
-- 빠른 기록 표에 종류 두 개를 더해요(새 표를 만들지 않아요).
--   'habit'      = 습관 한 줄. body는 이름, day는 만든 날.
--   'habitCheck' = 습관을 한 날. body는 습관 ID, day는 한 날, id는 'hc.' + 날 + '.' + 습관 ID.
-- 앱은 모르는 종류의 기록을 건너뛰어서, 이 종류를 모르는 앱에도 탈이 없어요.

alter table public.notes drop constraint notes_kind_check;
alter table public.notes add constraint notes_kind_check
  check (kind in ('event', 'note', 'idea', 'review', 'weekReview', 'habit', 'habitCheck'));
