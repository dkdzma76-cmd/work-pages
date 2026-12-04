-- 인산정진로상담부 : 2·3단계 증분 스키마
-- 반드시 schema.sql(1단계)을 먼저 실행한 뒤, 이 파일을 SQL Editor에서 한 번 실행하세요. (여러 번 실행해도 안전)

-- ───────── 앱 설정 (교시별 시작 시각 등) ─────────
create table if not exists public.app_settings (
  key text primary key,
  value jsonb not null
);
alter table public.app_settings enable row level security;
drop policy if exists p_set_sel on public.app_settings;
create policy p_set_sel on public.app_settings for select to authenticated using (true);
drop policy if exists p_set_w on public.app_settings;
create policy p_set_w on public.app_settings for all to authenticated using (public.is_teacher()) with check (public.is_teacher());
insert into public.app_settings (key, value)
values ('periods', '{"1":[8,50],"2":[9,50],"3":[10,50],"4":[11,50],"5":[13,30],"6":[14,30],"7":[15,30]}'::jsonb)
on conflict (key) do nothing;

-- ───────── 과제·제출물 확장 ─────────
alter table public.assigns add column if not exists topic text not null default '' check (char_length(topic) <= 30);
alter table public.submissions add column if not exists fb_good text not null default '' check (char_length(fb_good) <= 2000);
alter table public.submissions add column if not exists fb_improve text not null default '' check (char_length(fb_improve) <= 2000);
alter table public.submissions add column if not exists fb_next text not null default '' check (char_length(fb_next) <= 2000);
alter table public.submissions add column if not exists score int check (score between 0 and 100);

-- ───────── 글쓰기 도우미: 오류 노트 ─────────
create table if not exists public.error_notes (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('맞춤법','띄어쓰기','비문','문체','간결')),
  original text not null check (char_length(original) <= 200),
  suggestion text not null check (char_length(suggestion) <= 200),
  reason text not null default '' check (char_length(reason) <= 300),
  count int not null default 1,
  streak int not null default 0,
  mastered boolean not null default false,
  last_seen date not null default public.kst_today(),
  unique (student_id, kind, original, suggestion)
);
alter table public.error_notes enable row level security;
drop policy if exists p_en_sel on public.error_notes;
create policy p_en_sel on public.error_notes for select to authenticated using (student_id = auth.uid() or public.is_teacher());
drop policy if exists p_en_upd on public.error_notes;
create policy p_en_upd on public.error_notes for update to authenticated using (student_id = auth.uid()) with check (student_id = auth.uid());
drop policy if exists p_en_del on public.error_notes;
create policy p_en_del on public.error_notes for delete to authenticated using (student_id = auth.uid());

create or replace function public.record_errors(items jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare it jsonb; n int := 0; k text; o text; s text; r text;
begin
  if auth.uid() is null or jsonb_typeof(items) <> 'array' then raise exception 'not_allowed'; end if;
  for it in select * from jsonb_array_elements(items) loop
    n := n + 1; exit when n > 30;
    k := it->>'kind'; o := left(coalesce(it->>'original',''), 200); s := left(coalesce(it->>'suggestion',''), 200); r := left(coalesce(it->>'reason',''), 300);
    continue when k not in ('맞춤법','띄어쓰기','비문','문체','간결') or o = '' or s = '' or o = s;
    insert into public.error_notes (student_id, kind, original, suggestion, reason)
    values (auth.uid(), k, o, s, r)
    on conflict (student_id, kind, original, suggestion) do update
      set count = public.error_notes.count + 1, last_seen = public.kst_today(), reason = excluded.reason, mastered = false, streak = 0;
  end loop;
end $$;

-- ───────── AI 사용량 제한(서버 함수 전용) ─────────
create table if not exists public.ai_usage (
  user_id uuid not null,
  day date not null,
  n int not null default 0,
  primary key (user_id, day)
);
alter table public.ai_usage enable row level security;   -- 정책이 없으므로 앱에서는 접근 불가

create or replace function public.ai_bump(u uuid, lim int) returns boolean
language plpgsql security definer set search_path = public as $$
declare c int;
begin
  insert into public.ai_usage (user_id, day, n) values (u, public.kst_today(), 1)
  on conflict (user_id, day) do update set n = public.ai_usage.n + 1 where public.ai_usage.n < lim
  returning n into c;
  return c is not null;
end $$;
revoke all on function public.ai_bump(uuid, int) from public, anon, authenticated;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.ai_bump(uuid, int) to service_role;
  end if;
end $$;

-- ───────── 우수 보고서 갤러리 ─────────
create table if not exists public.gallery_posts (
  id uuid primary key default gen_random_uuid(),
  submission_id uuid not null unique references public.submissions(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default '추천' check (status in ('추천','동의','미동의','게시중단')),
  show_name boolean not null default false,
  recommended_on date not null default public.kst_today(),
  consent_on date
);
create table if not exists public.gallery_stamps (
  post_id uuid not null references public.gallery_posts(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('배울 점이 있어요','생각이 깊어요','표현이 좋아요','응원해요')),
  primary key (post_id, student_id, kind)
);
alter table public.gallery_posts enable row level security;
alter table public.gallery_stamps enable row level security;   -- 스탬프는 함수로만 다룹니다

drop policy if exists p_gp_sel on public.gallery_posts;
create policy p_gp_sel on public.gallery_posts for select to authenticated using (student_id = auth.uid() or public.is_teacher());
drop policy if exists p_gp_upd on public.gallery_posts;
create policy p_gp_upd on public.gallery_posts for update to authenticated using (public.is_teacher()) with check (public.is_teacher());
drop policy if exists p_gp_del on public.gallery_posts;
create policy p_gp_del on public.gallery_posts for delete to authenticated using (public.is_teacher());

create or replace function public.recommend_submission(sub uuid) returns void
language plpgsql security definer set search_path = public as $$
declare sid uuid;
begin
  if not public.is_teacher() then raise exception 'not_allowed'; end if;
  select student_id into sid from public.submissions where id = sub;
  if not found then raise exception 'not_allowed'; end if;
  insert into public.gallery_posts (submission_id, student_id) values (sub, sid) on conflict (submission_id) do nothing;
end $$;

create or replace function public.gallery_respond(post uuid, agree boolean, shown boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.gallery_posts
     set status = case when agree then '동의' else '미동의' end,
         show_name = (agree and coalesce(shown, false)),
         consent_on = public.kst_today()
   where id = post and student_id = auth.uid() and status <> '게시중단';
  if not found then raise exception 'not_allowed'; end if;
end $$;

create or replace function public.toggle_stamp(post uuid, k text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_allowed'; end if;
  if not exists (select 1 from public.gallery_posts where id = post and status = '동의') then raise exception 'not_allowed'; end if;
  if exists (select 1 from public.gallery_stamps where post_id = post and student_id = auth.uid() and kind = k) then
    delete from public.gallery_stamps where post_id = post and student_id = auth.uid() and kind = k;
  else
    insert into public.gallery_stamps (post_id, student_id, kind) values (post, auth.uid(), k);
  end if;
end $$;

-- 게시에 동의한 글만, 별칭(또는 본인이 허락한 이름)으로 보여 줍니다.
create or replace function public.gallery_list()
returns table (post_id uuid, topic text, title text, written_on date, author text, body text, stamps jsonb, mine text[], is_mine boolean)
language sql stable security definer set search_path = public as $$
  select p.id, a.topic, a.title, s.submitted_on,
         case when p.show_name and pr.name <> '' then pr.name else '3-' || coalesce(pr.cls::text, '?') || '반 친구' end,
         s.text,
         coalesce((select jsonb_object_agg(x.kind, x.c) from (select kind, count(*) c from public.gallery_stamps where post_id = p.id group by kind) x), '{}'::jsonb),
         coalesce((select array_agg(kind) from public.gallery_stamps where post_id = p.id and student_id = auth.uid()), '{}'),
         (p.student_id = auth.uid())
    from public.gallery_posts p
    join public.submissions s on s.id = p.submission_id
    join public.assigns a on a.id = s.assign_id
    join public.profiles pr on pr.id = p.student_id
   where p.status = '동의' and auth.uid() is not null
   order by s.submitted_on desc, p.id
$$;

-- 제출 글을 고치면 공개 동의가 풀리고 다시 동의를 받습니다.
create or replace function public.submit_work(a uuid, t text, f text[]) returns void
language plpgsql security definer set search_path = public as $$
declare v_due date; v_old text; v_id uuid;
begin
  if auth.uid() is null then raise exception 'not_allowed'; end if;
  select due into v_due from public.assigns where id = a;
  if not found then raise exception 'not_allowed'; end if;
  select text into v_old from public.submissions where assign_id = a and student_id = auth.uid();
  insert into public.submissions (assign_id, student_id, text, files, status, late, submitted_on)
  values (a, auth.uid(), coalesce(t,''), coalesce(f,'{}'), '제출', public.kst_today() > v_due, public.kst_today())
  on conflict (assign_id, student_id) do update
    set text = excluded.text,
        files = case when cardinality(excluded.files) > 0 then excluded.files else public.submissions.files end,
        status = '제출', late = excluded.late, submitted_on = excluded.submitted_on;
  if v_old is distinct from coalesce(t,'') then
    select id into v_id from public.submissions where assign_id = a and student_id = auth.uid();
    update public.gallery_posts set status = '추천', consent_on = null, show_name = false
     where submission_id = v_id and status = '동의';
  end if;
end $$;

-- ───────── 진로 포트폴리오 ─────────
create table if not exists public.portfolio_notes (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('검사','활동','기타')),
  title text not null check (char_length(title) between 1 and 100),
  summary text not null default '' check (char_length(summary) <= 1000),
  noted_on date not null default public.kst_today(),
  created_at timestamptz not null default now()
);
alter table public.portfolio_notes enable row level security;
drop policy if exists p_pn_sel on public.portfolio_notes;
create policy p_pn_sel on public.portfolio_notes for select to authenticated using (student_id = auth.uid() or public.is_teacher());
drop policy if exists p_pn_ins on public.portfolio_notes;
create policy p_pn_ins on public.portfolio_notes for insert to authenticated with check (student_id = auth.uid());
drop policy if exists p_pn_upd on public.portfolio_notes;
create policy p_pn_upd on public.portfolio_notes for update to authenticated using (student_id = auth.uid()) with check (student_id = auth.uid());
drop policy if exists p_pn_del on public.portfolio_notes;
create policy p_pn_del on public.portfolio_notes for delete to authenticated using (student_id = auth.uid());

-- ───────── 함수 권한 ─────────
revoke all on function public.record_errors(jsonb), public.recommend_submission(uuid), public.gallery_respond(uuid,boolean,boolean),
  public.toggle_stamp(uuid,text), public.gallery_list(), public.submit_work(uuid,text,text[]) from public, anon;
grant execute on function public.record_errors(jsonb), public.recommend_submission(uuid), public.gallery_respond(uuid,boolean,boolean),
  public.toggle_stamp(uuid,text), public.gallery_list(), public.submit_work(uuid,text,text[]) to authenticated;

revoke all on all tables in schema public from anon;
revoke all on public.ai_usage, public.gallery_stamps from authenticated;
