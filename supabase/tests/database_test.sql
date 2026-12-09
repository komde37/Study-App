-- 마이그레이션을 올린 DB에서 동기화 규칙, 행 단위 보안, AI 하루 횟수를 확인해요.
-- 실패하면 'FAIL: …'로 멈춰요. 실행: supabase/tests/run_database_test.sh
\set ON_ERROR_STOP 1

create function pg_temp.check(ok boolean, what text) returns void
language plpgsql
as $$
begin
  if ok is distinct from true then
    raise exception 'FAIL: %', what;
  end if;
end;
$$;

-- 사용자1로 로그인한 앱
set role authenticated;
set request.jwt.claim.sub = '11111111-1111-1111-1111-111111111111';

insert into public.subjects (user_id, id, name, palette_index, daily_goal_minutes, sort_order, archived, updated_at)
values ('11111111-1111-1111-1111-111111111111', 's1', '수학', 0, 60, 0, false, 1000)
on conflict (user_id, id) do update set name = excluded.name, updated_at = excluded.updated_at;
select pg_temp.check((select synced_us > 0 and seq > 0 from public.subjects where id = 's1'), '서버가 받은 시각과 순번을 매겨요');

insert into public.subjects (user_id, id, name, palette_index, daily_goal_minutes, sort_order, archived, updated_at)
values ('11111111-1111-1111-1111-111111111111', 's1', '옛이름', 0, 60, 0, false, 500)
on conflict (user_id, id) do update set name = excluded.name, updated_at = excluded.updated_at;
select pg_temp.check((select name = '수학' from public.subjects where id = 's1'), '더 오래된 고침은 받지 않아요');

insert into public.subjects (user_id, id, name, palette_index, daily_goal_minutes, sort_order, archived, updated_at)
values ('11111111-1111-1111-1111-111111111111', 's1', '새이름', 0, 60, 0, false, 2000)
on conflict (user_id, id) do update set name = excluded.name, updated_at = excluded.updated_at;
select pg_temp.check((select name = '새이름' and updated_at = 2000 from public.subjects where id = 's1'), '더 새 고침은 받아요');

do $$
begin
  begin
    insert into public.subjects (user_id, id, name, palette_index, daily_goal_minutes, sort_order, archived, updated_at)
    values ('22222222-2222-2222-2222-222222222222', 'x', '남의 줄', 0, 60, 0, false, 1);
    raise exception 'FAIL: 남의 user_id로 넣을 수 있어요';
  exception when insufficient_privilege then null;
  end;
  begin
    delete from public.subjects where id = 's1';
    raise exception 'FAIL: 줄을 지울 수 있어요';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.settings (user_id, key, value, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 'health.consent', '2026-12-05', 1);
    raise exception 'FAIL: 폰에만 두는 설정이 올라가요';
  exception when check_violation then null;
  end;
  begin
    insert into public.tasks (user_id, id, deleted, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 't0', false, 1);
    raise exception 'FAIL: 내용 없는 할 일이 들어가요';
  exception when check_violation then null;
  end;
  begin
    perform public.take_ai_quota('11111111-1111-1111-1111-111111111111', 3);
    raise exception 'FAIL: 앱이 횟수 함수를 부를 수 있어요';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.refund_ai_quota('11111111-1111-1111-1111-111111111111', current_date);
    raise exception 'FAIL: 앱이 횟수를 돌려받을 수 있어요';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.ai_usage values ('11111111-1111-1111-1111-111111111111', current_date, 0);
    raise exception 'FAIL: 앱이 ai_usage에 쓸 수 있어요';
  exception when insufficient_privilege then null;
  end;
end;
$$;

insert into public.settings (user_id, key, value, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'goal.adjust.2026-12-05', '30', 1),
       ('11111111-1111-1111-1111-111111111111', 'exam.date', '2027-11-18', 1);
select pg_temp.check((select count(*) = 2 from public.settings), '목표 탭 설정은 올라가요');

insert into public.tasks (user_id, id, subject_id, title, day, done, created_ms, updated_at)
values ('11111111-1111-1111-1111-111111111111', 't1', 's1', '기출 3회', '2026-12-05', false, 1, 1);
insert into public.tasks (user_id, id, subject_id, title, day, start_ms, done, created_ms, deleted, updated_at)
values ('11111111-1111-1111-1111-111111111111', 't1', null, null, null, null, null, null, true, 5)
on conflict (user_id, id) do update set subject_id = excluded.subject_id, title = excluded.title, day = excluded.day,
  start_ms = excluded.start_ms, done = excluded.done, created_ms = excluded.created_ms, deleted = excluded.deleted,
  updated_at = excluded.updated_at;
select pg_temp.check((select deleted and title is null from public.tasks where id = 't1'), '지움 표시는 내용을 비워요');

-- 연기한 할 일은 처음 날짜를 같이 올려요.
insert into public.tasks (user_id, id, subject_id, title, day, done, created_ms, moved_from, updated_at)
values ('11111111-1111-1111-1111-111111111111', 't2', 's1', '판례 정리', '2026-12-03', true, 1, '2026-12-02', 1);
select pg_temp.check((select moved_from = '2026-12-02' from public.tasks where id = 't2'), '처음 날짜가 올라가요');

-- 3차: 분류 없는 할 일과 타이머 기록도 올라가요(범용 일정 앱).
insert into public.tasks (user_id, id, subject_id, title, day, done, created_ms, updated_at)
values ('11111111-1111-1111-1111-111111111111', 't3', null, '장보기', '2026-12-10', false, 1, 1);
select pg_temp.check((select subject_id is null and title = '장보기' from public.tasks where id = 't3'), '분류 없는 할 일');
insert into public.study_sessions (user_id, id, subject_id, task_id, start_ms, end_ms, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'u1', null, 't3', 1000, 2000, 1);
select pg_temp.check((select subject_id is null from public.study_sessions where id = 'u1'), '분류 없는 타이머 기록');
do $$
begin
  begin
    insert into public.tasks (user_id, id, subject_id, title, day, done, created_ms, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 't4', null, null, '2026-12-10', false, 1, 1);
    raise exception 'FAIL: 제목 없는 할 일이 들어가요';
  exception when check_violation then null;
  end;
  begin
    insert into public.study_sessions (user_id, id, subject_id, start_ms, end_ms, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 'u2', null, 2000, 1000, 1);
    raise exception 'FAIL: 끝이 시작보다 이른 타이머 기록이 들어가요';
  exception when check_violation then null;
  end;
end;
$$;

-- 3차: 할 일 상태(보류 · 제외). 예전 기록은 진행 중(비어 있음)이에요.
select pg_temp.check((select state is null from public.tasks where id = 't3'), '예전 할 일은 진행 중');
update public.tasks set state = 'hold', updated_at = 2 where id = 't3';
insert into public.tasks (user_id, id, subject_id, title, day, done, created_ms, state, updated_at)
values ('11111111-1111-1111-1111-111111111111', 't5', null, '안 읽은 메일 정리', '2026-12-10', false, 1, 'drop', 1);
select pg_temp.check((select count(*) = 2 from public.tasks where state in ('hold', 'drop')), '보류 · 제외가 올라가요');
insert into public.tasks (user_id, id, subject_id, title, day, done, created_ms, state, updated_at)
values ('11111111-1111-1111-1111-111111111111', 't7', null, '장보기', '2026-12-07', false, 1, 'week', 1);
select pg_temp.check((select state = 'week' from public.tasks where id = 't7'), '이번 주 할 일이 올라가요');
do $$
begin
  begin
    insert into public.tasks (user_id, id, subject_id, title, day, done, created_ms, state, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 't6', null, '?', '2026-12-10', false, 1, 'later', 1);
    raise exception 'FAIL: 모르는 상태의 할 일이 들어가요';
  exception when check_violation then null;
  end;
end;
$$;

-- 빠른 기록: 일정 · 메모 · 생각 · 하루 회고.
insert into public.notes (user_id, id, day, kind, body, start_ms, end_ms, created_ms, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'n1', '2026-12-05', 'event', '스터디', 1000, 4600, 1, 1),
       ('11111111-1111-1111-1111-111111111111', 'n2', '2026-12-05', 'idea', '오답은 이유부터 적기', null, null, 1, 1),
       ('11111111-1111-1111-1111-111111111111', 'review.2026-12-05', '2026-12-05', 'review', '오전에 집중이 잘 됐어요',
        null, null, 1, 1);
select pg_temp.check((select count(*) = 3 and min(seq) > 0 from public.notes), '기록이 올라가고 순번이 매겨져요');
do $$
begin
  begin
    insert into public.notes (user_id, id, day, kind, body, created_ms, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 'n3', '2026-12-05', 'secret', '?', 1, 1);
    raise exception 'FAIL: 모르는 종류의 기록이 들어가요';
  exception when check_violation then null;
  end;
  begin
    insert into public.notes (user_id, id, day, kind, body, start_ms, end_ms, created_ms, updated_at)
    values ('11111111-1111-1111-1111-111111111111', 'n4', '2026-12-05', 'event', '거꾸로', 5000, 1000, 1, 1);
    raise exception 'FAIL: 끝이 시작보다 이른 일정이 들어가요';
  exception when check_violation then null;
  end;
  begin
    delete from public.notes where id = 'n1';
    raise exception 'FAIL: 기록을 지울 수 있어요';
  exception when insufficient_privilege then null;
  end;
end;
$$;
insert into public.notes (user_id, id, deleted, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'n2', true, 5)
on conflict (user_id, id) do update set day = excluded.day, kind = excluded.kind, body = excluded.body,
  start_ms = excluded.start_ms, end_ms = excluded.end_ms, created_ms = excluded.created_ms, deleted = excluded.deleted,
  updated_at = excluded.updated_at;
select pg_temp.check((select deleted and body is null from public.notes where id = 'n2'), '기록 지움 표시는 내용을 비워요');
insert into public.notes (user_id, id, day, kind, body, created_ms, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'weekreview.2026-11-30', '2026-11-30', 'weekReview',
        '수요일 출장으로 운동을 못 함', 1, 1);
select pg_temp.check((select kind = 'weekReview' from public.notes where id = 'weekreview.2026-11-30'),
  '주간 회고가 올라가요');
insert into public.notes (user_id, id, day, kind, body, created_ms, updated_at)
values ('11111111-1111-1111-1111-111111111111', 'h1', '2026-12-01', 'habit', '30분 걷기', 1, 1),
       ('11111111-1111-1111-1111-111111111111', 'hc.2026-12-02.h1', '2026-12-02', 'habitCheck', 'h1', 1, 1);
select pg_temp.check((select count(*) = 2 from public.notes where kind in ('habit', 'habitCheck')),
  '습관과 한 날이 올라가요');

-- 사용자2는 사용자1의 줄을 보지도 고치지도 못해요.
set request.jwt.claim.sub = '22222222-2222-2222-2222-222222222222';
select pg_temp.check((select count(*) = 0 from public.subjects), '남의 줄이 보여요');
select pg_temp.check((select count(*) = 0 from public.notes), '남의 기록이 보여요');
update public.subjects set name = '덮어쓰기', updated_at = 99999 where id = 's1';
set request.jwt.claim.sub = '11111111-1111-1111-1111-111111111111';
select pg_temp.check((select name = '새이름' from public.subjects where id = 's1'), '남이 내 줄을 고쳤어요');
reset role;

set role anon;
do $$
begin
  begin
    perform count(*) from public.subjects;
    raise exception 'FAIL: 로그인하지 않은 요청이 표를 읽어요';
  exception when insufficient_privilege then null;
  end;
end;
$$;
reset role;

-- now-reason 함수(service_role)의 하루 횟수
set role service_role;
select pg_temp.check((select remaining = 2 from public.take_ai_quota('11111111-1111-1111-1111-111111111111', 3)), '1회째');
select pg_temp.check((select remaining = 1 from public.take_ai_quota('11111111-1111-1111-1111-111111111111', 3)), '2회째');
select pg_temp.check((select remaining = 0 from public.take_ai_quota('11111111-1111-1111-1111-111111111111', 3)), '3회째');
select pg_temp.check((select remaining = -1 from public.take_ai_quota('11111111-1111-1111-1111-111111111111', 3)), '4회째는 막혀요');
select pg_temp.check(public.ai_quota_used('11111111-1111-1111-1111-111111111111') = 3, '막힌 시도는 세지 않아요');
select public.refund_ai_quota('11111111-1111-1111-1111-111111111111', public.korea_today());
select pg_temp.check((select remaining = 0 from public.take_ai_quota('11111111-1111-1111-1111-111111111111', 3)), '돌려주면 한 번 더');
select pg_temp.check((select remaining = -1 from public.take_ai_quota('22222222-2222-2222-2222-222222222222', 0)), '한도 0이면 못 써요');
select pg_temp.check(public.ai_quota_used('22222222-2222-2222-2222-222222222222') = 0, '사용자마다 따로 세요');
reset role;

set role authenticated;
set request.jwt.claim.sub = '11111111-1111-1111-1111-111111111111';
select pg_temp.check((select used = 3 from public.ai_usage), '자기 횟수는 읽어요');
reset role;

-- 계정을 지우면 서버의 기록도 모두 지워져요.
delete from auth.users where id = '11111111-1111-1111-1111-111111111111';
select pg_temp.check(
  (select count(*) from public.subjects) + (select count(*) from public.tasks) + (select count(*) from public.settings)
    + (select count(*) from public.ai_usage) + (select count(*) from public.notes) = 0,
  '계정 삭제 뒤에 기록이 남아요');

\echo 'database_test: 모두 통과'
