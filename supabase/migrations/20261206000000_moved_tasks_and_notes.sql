-- 수험 플래너 2차 기본 기능: 연기한 할 일의 처음 날짜, 빠른 기록(일정 · 메모 · 생각 · 하루 회고).
--
-- 규칙은 20261205000000_sync_and_ai_quota.sql과 같아요(고친 시각이 늦은 쪽이 이김, 지움 표시, 받은 순서).

-- 연기해서 다른 날로 옮긴 할 일의 처음 날. 주간 기록에 "수 → 목"으로 보여요.
alter table public.tasks add column moved_from text check (moved_from ~ '^\d{4}-\d{2}-\d{2}$');

-- 빠른 기록. 할 일은 tasks에 있고, 여기는 그 밖의 것이에요.
-- kind: event(앱에서 적은 일정, 고정 약속이라 다시 배치할 때 피해요), note(메모), idea(생각), review(하루 회고, 하루 하나).
create table public.notes (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null check (char_length(id) between 1 and 40),
  day text check (day ~ '^\d{4}-\d{2}-\d{2}$'),
  kind text check (kind in ('event', 'note', 'idea', 'review')),
  body text check (char_length(body) between 1 and 200),
  start_ms bigint,
  end_ms bigint,
  created_ms bigint,
  deleted boolean not null default false,
  updated_at bigint not null,
  synced_us bigint not null default 0,
  seq bigint not null default 0,
  primary key (user_id, id),
  check (deleted or (day is not null and kind is not null and body is not null and created_ms is not null)),
  check (end_ms is null or (start_ms is not null and end_ms >= start_ms))
);

create trigger notes_sync_stamp before insert or update on public.notes
  for each row execute function public.sync_stamp();

create index notes_pull on public.notes (user_id, synced_us, seq);

alter table public.notes enable row level security;

create policy "notes: 본인 줄 읽기" on public.notes
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "notes: 본인 줄 넣기" on public.notes
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "notes: 본인 줄 고치기" on public.notes
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

revoke all on public.notes from anon;
revoke delete, truncate on public.notes from authenticated;
