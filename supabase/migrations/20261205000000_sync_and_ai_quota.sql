-- 수험 플래너 2차: 공부 기록 동기화 표와 AI 문구 하루 횟수.
--
-- 규칙(개발 준비서 "2차안"):
-- * 줄마다 폰이 마지막으로 고친 시각(updated_at, 밀리초)을 같이 받아요. 더 오래된 고침은 받지 않아요.
-- * 지운 줄은 deleted = true인 "지움 표시"로 남기고, 내용 열은 비워요.
-- * 서버가 받은 시각(synced_us, 마이크로초)과 순번(seq)을 트리거가 매겨요. 폰은 이 둘로 새 줄을 받아요.
-- * 건강 기록은 여기 없어요. 폰 밖으로 보내지 않아요.

-- 동기화 표 넷이 같이 쓰는 순번.
create sequence public.sync_seq;
grant usage on sequence public.sync_seq to authenticated;

create function public.sync_stamp() returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- 마지막에 고친 것이 이겨요. 같은 시각은 같은 고침을 다시 보낸 것이라 받아요.
  if tg_op = 'UPDATE' and new.updated_at < old.updated_at then
    return null;
  end if;
  new.synced_us := floor(extract(epoch from clock_timestamp()) * 1000000)::bigint;
  new.seq := nextval('public.sync_seq');
  return new;
end;
$$;

-- 과목. 공부 기록이 남아 있어서 지우지 않고 archived로 숨겨요.
create table public.subjects (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null check (char_length(id) between 1 and 40),
  name text check (char_length(name) between 1 and 20),
  palette_index integer check (palette_index between 0 and 99),
  daily_goal_minutes integer check (daily_goal_minutes between 0 and 1440),
  sort_order integer,
  archived boolean,
  deleted boolean not null default false,
  updated_at bigint not null,
  synced_us bigint not null default 0,
  seq bigint not null default 0,
  primary key (user_id, id),
  check (deleted or (name is not null and palette_index is not null and daily_goal_minutes is not null
    and sort_order is not null and archived is not null))
);

-- 할 일. 캘린더 일정 연결은 폰마다 달라서 올리지 않아요.
create table public.tasks (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null check (char_length(id) between 1 and 40),
  subject_id text check (char_length(subject_id) between 1 and 40),
  title text check (char_length(title) between 1 and 60),
  day text check (day ~ '^\d{4}-\d{2}-\d{2}$'),
  start_ms bigint,
  done boolean,
  created_ms bigint,
  deleted boolean not null default false,
  updated_at bigint not null,
  synced_us bigint not null default 0,
  seq bigint not null default 0,
  primary key (user_id, id),
  check (deleted or (subject_id is not null and title is not null and day is not null and done is not null
    and created_ms is not null))
);

-- 끝난 타이머 기록. 재고 있는 중인 기록은 멈춘 뒤에 올려요.
create table public.study_sessions (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null check (char_length(id) between 1 and 40),
  subject_id text check (char_length(subject_id) between 1 and 40),
  task_id text check (char_length(task_id) between 1 and 40),
  start_ms bigint,
  end_ms bigint,
  deleted boolean not null default false,
  updated_at bigint not null,
  synced_us bigint not null default 0,
  seq bigint not null default 0,
  primary key (user_id, id),
  check (deleted or (subject_id is not null and start_ms is not null and end_ms is not null and end_ms >= start_ms))
);

-- 목표 탭 설정. 폰마다 따로인 값(알림, 건강 기록 동의, AI 동의 등)은 받지 않아요.
create table public.settings (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  key text not null check (key in ('exam.name', 'exam.date', 'accent', 'goal.suggest')
    or key ~ '^goal\.adjust\.\d{4}-\d{2}-\d{2}$'),
  value text check (char_length(value) <= 200),
  deleted boolean not null default false,
  updated_at bigint not null,
  synced_us bigint not null default 0,
  seq bigint not null default 0,
  primary key (user_id, key),
  check (deleted or value is not null)
);

create trigger subjects_sync_stamp before insert or update on public.subjects
  for each row execute function public.sync_stamp();
create trigger tasks_sync_stamp before insert or update on public.tasks
  for each row execute function public.sync_stamp();
create trigger study_sessions_sync_stamp before insert or update on public.study_sessions
  for each row execute function public.sync_stamp();
create trigger settings_sync_stamp before insert or update on public.settings
  for each row execute function public.sync_stamp();

-- 폰이 "이 시각 뒤에 받은 줄"을 차례로 읽을 때 쓰는 색인.
create index subjects_pull on public.subjects (user_id, synced_us, seq);
create index tasks_pull on public.tasks (user_id, synced_us, seq);
create index study_sessions_pull on public.study_sessions (user_id, synced_us, seq);
create index settings_pull on public.settings (user_id, synced_us, seq);

-- 행 단위 보안: 로그인한 사람은 자기 줄만 읽고 넣고 고쳐요. 지우기는 지움 표시로만 해요.
alter table public.subjects enable row level security;
alter table public.tasks enable row level security;
alter table public.study_sessions enable row level security;
alter table public.settings enable row level security;

create policy "subjects: 본인 줄 읽기" on public.subjects
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "subjects: 본인 줄 넣기" on public.subjects
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "subjects: 본인 줄 고치기" on public.subjects
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "tasks: 본인 줄 읽기" on public.tasks
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "tasks: 본인 줄 넣기" on public.tasks
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "tasks: 본인 줄 고치기" on public.tasks
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "study_sessions: 본인 줄 읽기" on public.study_sessions
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "study_sessions: 본인 줄 넣기" on public.study_sessions
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "study_sessions: 본인 줄 고치기" on public.study_sessions
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "settings: 본인 줄 읽기" on public.settings
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "settings: 본인 줄 넣기" on public.settings
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "settings: 본인 줄 고치기" on public.settings
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

-- 로그인하지 않은 요청(anon)은 표에 손대지 못해요. 지우기는 로그인한 사람도 못 해요.
revoke all on public.subjects, public.tasks, public.study_sessions, public.settings from anon;
revoke delete, truncate on public.subjects, public.tasks, public.study_sessions, public.settings from authenticated;

-- AI 문구 하루 횟수. 날짜는 한국 시간이에요.
create table public.ai_usage (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  used integer not null default 0 check (used >= 0),
  primary key (user_id, day)
);

alter table public.ai_usage enable row level security;
create policy "ai_usage: 본인 줄 읽기" on public.ai_usage
  for select to authenticated using ((select auth.uid()) = user_id);
revoke all on public.ai_usage from anon;
revoke insert, update, delete, truncate on public.ai_usage from authenticated;

create function public.korea_today() returns date
language sql
stable
set search_path = ''
as $$
  select (now() at time zone 'Asia/Seoul')::date;
$$;

-- 한 번 쓰기. 남은 횟수와 센 날짜를 돌려줘요. 다 썼으면 remaining이 -1이에요.
create function public.take_ai_quota(p_user uuid, p_limit integer)
returns table (remaining integer, quota_day date)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_day date := public.korea_today();
  v_used integer;
begin
  if p_limit is null or p_limit <= 0 then
    return query select -1, v_day;
    return;
  end if;
  insert into public.ai_usage as u (user_id, day, used)
  values (p_user, v_day, 1)
  on conflict (user_id, day) do update set used = u.used + 1 where u.used < p_limit
  returning used into v_used;
  return query select case when v_used is null then -1 else p_limit - v_used end, v_day;
end;
$$;

-- 실패한 호출의 횟수를 돌려줘요. 센 날짜를 같이 받아서 자정을 넘겨도 맞는 날에서 빼요.
create function public.refund_ai_quota(p_user uuid, p_day date) returns void
language sql
security definer
set search_path = ''
as $$
  update public.ai_usage set used = used - 1 where user_id = p_user and day = p_day and used > 0;
$$;

-- 오늘 쓴 횟수.
create function public.ai_quota_used(p_user uuid) returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select used from public.ai_usage where user_id = p_user and day = public.korea_today()), 0);
$$;

-- 횟수 함수는 서버 함수(now-reason)만 불러요. 앱이 직접 부르면 횟수를 마음대로 돌려받을 수 있어서 막아요.
revoke all on function public.take_ai_quota(uuid, integer) from public, anon, authenticated;
revoke all on function public.refund_ai_quota(uuid, date) from public, anon, authenticated;
revoke all on function public.ai_quota_used(uuid) from public, anon, authenticated;
grant execute on function public.take_ai_quota(uuid, integer) to service_role;
grant execute on function public.refund_ai_quota(uuid, date) to service_role;
grant execute on function public.ai_quota_used(uuid) to service_role;
