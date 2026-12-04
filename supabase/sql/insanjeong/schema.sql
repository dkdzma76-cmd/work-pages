-- 인산정진로상담부 : Supabase 스키마 (Supabase > SQL Editor 에서 한 번 실행)
-- 모든 표에 행 단위 보안(RLS)을 켜 두었습니다.
-- 학생: 본인 상담·본인 제출물만 접근 / 교사: 전체 접근 / 비로그인: 접근 불가

create extension if not exists pgcrypto;

-- ───────── 공통 함수 ─────────
create or replace function public.kst_today() returns date
language sql stable as $$ select (now() at time zone 'Asia/Seoul')::date $$;

-- ───────── 프로필 ─────────
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  sid text unique not null,                       -- 학번(5자리) 또는 teacher
  name text not null default '',
  cls int check (cls between 1 and 9),
  role text not null default 'student' check (role in ('student','teacher')),
  created_at timestamptz not null default now()
);

create or replace function public.is_teacher() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'teacher')
$$;

-- ───────── 상담 ─────────
create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  topic text not null check (topic in ('진로','진학','취업','복교')),
  mode text not null check (mode in ('대면','온라인')),
  content text not null default '' check (char_length(content) <= 1000),
  date date not null,
  p int not null check (p between 1 and 7),
  status text not null default '신청' check (status in ('신청','확정','조정제안','거절','취소')),
  proposal_date date,
  proposal_p int check (proposal_p between 1 and 7),
  todo text not null default '' check (char_length(todo) <= 1000),   -- 학생에게 보이는 "다음까지 할 일"
  created_at timestamptz not null default now()
);
-- 같은 시간에 두 명이 예약하지 못하게 DB가 막습니다(중복 예약 방지).
create unique index if not exists bookings_active_slot on public.bookings (date, p) where status in ('신청','확정');
create index if not exists bookings_student on public.bookings (student_id);

-- 교사 전용 메모는 별도 표(학생은 읽을 수 없음)
create table if not exists public.booking_memos (
  booking_id uuid primary key references public.bookings(id) on delete cascade,
  memo text not null default ''
);

create table if not exists public.chat_messages (
  id bigint generated always as identity primary key,
  booking_id uuid not null references public.bookings(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists chat_booking on public.chat_messages (booking_id, id);

create table if not exists public.closed_slots (
  date date not null,
  p int not null check (p between 1 and 7),
  primary key (date, p)
);

-- 시간표 규칙: 월 1교시(회의) 제외, 금 7교시 없음, 주말 없음, 교사가 닫은 시간 불가
create or replace function public.validate_booking() returns trigger
language plpgsql security definer set search_path = public as $$
declare w int;
begin
  if new.status in ('신청','확정') then
    w := extract(dow from new.date);
    if w in (0,6) or (w = 1 and new.p < 2) or (w = 5 and new.p > 6) then raise exception 'invalid_slot'; end if;
    if exists (select 1 from public.closed_slots c where c.date = new.date and c.p = new.p) then raise exception 'slot_closed'; end if;
    if tg_op = 'INSERT' and new.date <= public.kst_today() then raise exception 'too_late'; end if;
  end if;
  if new.status = '조정제안' then
    if new.proposal_date is null or new.proposal_p is null then raise exception 'invalid_slot'; end if;
    w := extract(dow from new.proposal_date);
    if w in (0,6) or (w = 1 and new.proposal_p < 2) or (w = 5 and new.proposal_p > 6) then raise exception 'invalid_slot'; end if;
    if exists (select 1 from public.closed_slots c where c.date = new.proposal_date and c.p = new.proposal_p) then raise exception 'slot_closed'; end if;
  end if;
  return new;
end $$;
drop trigger if exists trg_validate_booking on public.bookings;
create trigger trg_validate_booking before insert or update of date, p, status, proposal_date, proposal_p
  on public.bookings for each row execute function public.validate_booking();

-- ───────── 수업·과제·공지 ─────────
create table if not exists public.assigns (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  due date not null,
  "desc" text not null default '',
  created_at timestamptz not null default now()
);
create table if not exists public.lessons (
  id uuid primary key default gen_random_uuid(),
  date date not null,
  title text not null,
  goal text not null default '',
  links jsonb not null default '[]'::jsonb,
  sheet text not null default '',
  hw text not null default '',
  assign_id uuid references public.assigns(id) on delete set null,
  created_at timestamptz not null default now()
);
create table if not exists public.notices (
  id uuid primary key default gen_random_uuid(),
  text text not null check (char_length(text) between 1 and 500),
  created_on date not null default public.kst_today()
);
create table if not exists public.submissions (
  id uuid primary key default gen_random_uuid(),
  assign_id uuid not null references public.assigns(id) on delete cascade,
  student_id uuid not null references public.profiles(id) on delete cascade,
  text text not null default '' check (char_length(text) <= 20000),
  files text[] not null default '{}',          -- "저장경로|원래파일이름"
  status text not null default '제출' check (status in ('제출','피드백')),
  fb text not null default '',
  late boolean not null default false,
  submitted_on date not null default public.kst_today(),
  unique (assign_id, student_id)
);

-- ───────── 학생이 호출하는 안전한 함수(RPC) ─────────
-- 다른 학생의 상담 내용은 숨기고, 이미 찬 시간만 알려 줍니다.
create or replace function public.taken_slots() returns table(id uuid, date date, p int)
language sql stable security definer set search_path = public as $$
  select b.id, b.date, b.p from public.bookings b
   where auth.uid() is not null and b.status in ('신청','확정') and b.date >= public.kst_today()
  union all
  select b.id, b.proposal_date, b.proposal_p from public.bookings b
   where auth.uid() is not null and b.status = '조정제안' and b.proposal_date >= public.kst_today()
$$;

create or replace function public.student_cancel(b uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.bookings set status = '취소', proposal_date = null, proposal_p = null
   where id = b and student_id = auth.uid() and status in ('신청','확정','조정제안') and date > public.kst_today();
  if not found then raise exception 'not_allowed'; end if;
end $$;

create or replace function public.student_change(b uuid, d date, pp int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if d <= public.kst_today() then raise exception 'too_late'; end if;
  update public.bookings set date = d, p = pp, status = '신청', proposal_date = null, proposal_p = null
   where id = b and student_id = auth.uid() and status in ('신청','확정') and date > public.kst_today();
  if not found then raise exception 'not_allowed'; end if;
end $$;

create or replace function public.student_respond(b uuid, accept boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if accept then
    update public.bookings set date = proposal_date, p = proposal_p, status = '확정', proposal_date = null, proposal_p = null
     where id = b and student_id = auth.uid() and status = '조정제안';
  else
    update public.bookings set status = '취소', proposal_date = null, proposal_p = null
     where id = b and student_id = auth.uid() and status = '조정제안';
  end if;
  if not found then raise exception 'not_allowed'; end if;
end $$;

create or replace function public.submit_work(a uuid, t text, f text[]) returns void
language plpgsql security definer set search_path = public as $$
declare v_due date;
begin
  if auth.uid() is null then raise exception 'not_allowed'; end if;
  select due into v_due from public.assigns where id = a;
  if not found then raise exception 'not_allowed'; end if;
  insert into public.submissions (assign_id, student_id, text, files, status, late, submitted_on)
  values (a, auth.uid(), coalesce(t,''), coalesce(f,'{}'), '제출', public.kst_today() > v_due, public.kst_today())
  on conflict (assign_id, student_id) do update
    set text = excluded.text,
        files = case when cardinality(excluded.files) > 0 then excluded.files else public.submissions.files end,
        status = '제출', late = excluded.late, submitted_on = excluded.submitted_on;
end $$;

revoke all on function public.taken_slots(), public.student_cancel(uuid), public.student_change(uuid,date,int),
  public.student_respond(uuid,boolean), public.submit_work(uuid,text,text[]) from public, anon;
grant execute on function public.taken_slots(), public.student_cancel(uuid), public.student_change(uuid,date,int),
  public.student_respond(uuid,boolean), public.submit_work(uuid,text,text[]) to authenticated;

-- ───────── 행 단위 보안(RLS) ─────────
alter table public.profiles       enable row level security;
alter table public.bookings       enable row level security;
alter table public.booking_memos  enable row level security;
alter table public.chat_messages  enable row level security;
alter table public.closed_slots   enable row level security;
alter table public.assigns        enable row level security;
alter table public.lessons        enable row level security;
alter table public.notices        enable row level security;
alter table public.submissions    enable row level security;

drop policy if exists p_profiles_sel on public.profiles;
create policy p_profiles_sel on public.profiles for select to authenticated using (id = auth.uid() or public.is_teacher());

drop policy if exists p_bookings_sel on public.bookings;
create policy p_bookings_sel on public.bookings for select to authenticated using (student_id = auth.uid() or public.is_teacher());
drop policy if exists p_bookings_ins on public.bookings;
create policy p_bookings_ins on public.bookings for insert to authenticated
  with check (student_id = auth.uid() and status = '신청' and proposal_date is null and todo = '');
drop policy if exists p_bookings_upd on public.bookings;
create policy p_bookings_upd on public.bookings for update to authenticated using (public.is_teacher()) with check (public.is_teacher());
drop policy if exists p_bookings_del on public.bookings;
create policy p_bookings_del on public.bookings for delete to authenticated using (public.is_teacher());

drop policy if exists p_memos_all on public.booking_memos;
create policy p_memos_all on public.booking_memos for all to authenticated using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists p_chat_sel on public.chat_messages;
create policy p_chat_sel on public.chat_messages for select to authenticated using (
  exists (select 1 from public.bookings b where b.id = booking_id and (b.student_id = auth.uid() or public.is_teacher())));
drop policy if exists p_chat_ins on public.chat_messages;
create policy p_chat_ins on public.chat_messages for insert to authenticated with check (
  sender_id = auth.uid() and exists (select 1 from public.bookings b where b.id = booking_id
    and b.mode = '온라인' and b.status = '확정' and (b.student_id = auth.uid() or public.is_teacher())));

drop policy if exists p_closed_sel on public.closed_slots;
create policy p_closed_sel on public.closed_slots for select to authenticated using (true);
drop policy if exists p_closed_w on public.closed_slots;
create policy p_closed_w on public.closed_slots for all to authenticated using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists p_assigns_sel on public.assigns;
create policy p_assigns_sel on public.assigns for select to authenticated using (true);
drop policy if exists p_assigns_w on public.assigns;
create policy p_assigns_w on public.assigns for all to authenticated using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists p_lessons_sel on public.lessons;
create policy p_lessons_sel on public.lessons for select to authenticated using (true);
drop policy if exists p_lessons_w on public.lessons;
create policy p_lessons_w on public.lessons for all to authenticated using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists p_notices_sel on public.notices;
create policy p_notices_sel on public.notices for select to authenticated using (true);
drop policy if exists p_notices_w on public.notices;
create policy p_notices_w on public.notices for all to authenticated using (public.is_teacher()) with check (public.is_teacher());

drop policy if exists p_subs_sel on public.submissions;
create policy p_subs_sel on public.submissions for select to authenticated using (student_id = auth.uid() or public.is_teacher());
drop policy if exists p_subs_upd on public.submissions;
create policy p_subs_upd on public.submissions for update to authenticated using (public.is_teacher()) with check (public.is_teacher());
drop policy if exists p_subs_del on public.submissions;
create policy p_subs_del on public.submissions for delete to authenticated using (public.is_teacher());

-- 비로그인(anon)은 아무 표도 읽지 못하게 권한 회수
revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;

-- ───────── 파일 저장소(과제 사진·문서) ─────────
-- 경로 규칙: <과제id>/<학생uid>/<파일>  · 비공개 · 파일당 10MB
insert into storage.buckets (id, name, public, file_size_limit)
values ('submissions', 'submissions', false, 10485760)
on conflict (id) do update set public = false, file_size_limit = 10485760;

drop policy if exists s_sub_ins on storage.objects;
create policy s_sub_ins on storage.objects for insert to authenticated
  with check (bucket_id = 'submissions' and (storage.foldername(name))[2] = auth.uid()::text);
drop policy if exists s_sub_sel on storage.objects;
create policy s_sub_sel on storage.objects for select to authenticated
  using (bucket_id = 'submissions' and ((storage.foldername(name))[2] = auth.uid()::text or public.is_teacher()));
drop policy if exists s_sub_del on storage.objects;
create policy s_sub_del on storage.objects for delete to authenticated
  using (bucket_id = 'submissions' and public.is_teacher());
