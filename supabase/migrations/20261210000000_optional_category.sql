-- 일정 플래너 3차: 할 일과 타이머 기록의 분류(옛 과목)를 고르지 않아도 돼요.
--
-- 앱이 범용 일정 앱이 되면서, 할 일은 분류 없이도 적을 수 있어요(앱 DB 6판과 같아요).
-- 분류가 있으면 지금처럼 1~40자 ID예요(tasks_subject_id_check · study_sessions_subject_id_check는 그대로).

alter table public.tasks drop constraint tasks_check;
alter table public.tasks add constraint tasks_live_check
  check (deleted or (title is not null and day is not null and done is not null and created_ms is not null));

alter table public.study_sessions drop constraint study_sessions_check;
alter table public.study_sessions add constraint study_sessions_live_check
  check (deleted or (start_ms is not null and end_ms is not null and end_ms >= start_ms));
