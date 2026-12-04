-- 인산정진로상담부 v1.1.0 : 학생이 일회용 코드로 비밀번호를 직접 만들기 + 관리자 + 버전 기록
-- 실행 순서: schema.sql → schema_v2.sql → schema_grants.sql → 이 파일. 여러 번 실행해도 안전합니다.
--
-- 흐름
--   1) 교사가 issue_setup_codes(['30101',...]) → 학생별 6자리 일회용 코드가 한 번만 화면에 나옴(DB에는 해시만 저장)
--      이때 그 학생의 기존 비밀번호는 바로 막힘(무작위로 바뀜) → "비밀번호 초기화"와 같은 동작
--   2) 학생이 로그인 화면 "비밀번호 만들기"에서 claim_account(학번, 코드, 새 비밀번호) 호출
--      코드는 1회용, 5번 틀리면 잠김(교사가 재발급해야 풀림)
--   3) 교사·관리자는 비밀번호를 볼 수 없습니다.

create extension if not exists pgcrypto with schema extensions;

-- ───────── 관리자 표시 ─────────
alter table public.profiles add column if not exists is_admin boolean not null default false;
-- profiles에는 update 정책이 없으므로 사용자가 스스로 is_admin을 켤 수 없습니다.

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and is_admin)
$$;

-- 관리자 = 교사 계정 (2026-12-04 결정. 나중에 따로 나누려면 다른 계정의 is_admin을 켜고 이 줄을 바꾸세요)
update public.profiles set is_admin = true where sid = 'teacher';

-- ───────── 코드 보관 (API로 접근 불가한 스키마) ─────────
create schema if not exists admin_private;
revoke all on schema admin_private from public, anon, authenticated;

create table if not exists admin_private.setup_codes (
  user_id   uuid primary key references auth.users(id) on delete cascade,
  code_hash text,                       -- null = 코드 없음(사용 완료)
  tries     int not null default 0,
  issued_at timestamptz,
  pw_set_at timestamptz                 -- 학생이 직접 비밀번호를 만든 시각
);
alter table admin_private.setup_codes enable row level security;   -- 정책 없음 = API로는 아무도 못 읽음 (함수만 접근)

-- 이전 방식(관리자가 정한 초기 비밀번호) 폐지
drop table if exists admin_private.initial_passwords;

-- 6자리 코드 (헷갈리는 0 O 1 I 제외)
create or replace function admin_private.new_code() returns text
language plpgsql volatile set search_path = public, extensions as $$
declare a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; b bytea := gen_random_bytes(6); s text := ''; i int;
begin
  for i in 0..5 loop s := s || substr(a, (get_byte(b, i) % 32) + 1, 1); end loop;
  return s;
end $$;

-- 코드 발급 공통 처리: 기존 비밀번호 막기 + 로그인 세션 끊기 + 코드 저장
create or replace function admin_private.issue_one(uid uuid) returns text
language plpgsql volatile security definer set search_path = public, extensions as $$
declare c text := admin_private.new_code();
begin
  update auth.users set encrypted_password = crypt(encode(gen_random_bytes(24), 'base64'), gen_salt('bf')), updated_at = now() where id = uid;
  delete from auth.refresh_tokens where user_id = uid::text;
  delete from auth.sessions where user_id = uid;
  insert into admin_private.setup_codes(user_id, code_hash, tries, issued_at, pw_set_at)
  values (uid, crypt(c, gen_salt('bf', 8)), 0, now(), null)
  on conflict (user_id) do update set code_hash = excluded.code_hash, tries = 0, issued_at = now(), pw_set_at = null;
  return c;
end $$;

-- ───────── 교사: 코드 발급 ─────────
-- 학생은 교사가, 교사 계정은 관리자만 발급할 수 있습니다. 자기 자신은 발급할 수 없습니다(실수로 잠기는 것 방지).
create or replace function public.issue_setup_codes(sids text[])
returns table(sid text, name text, code text)
language plpgsql volatile security definer set search_path = public, extensions as $$
declare p record;
begin
  if not public.is_teacher() then raise exception 'not_allowed'; end if;
  for p in select pr.id, pr.sid, pr.name, pr.role from public.profiles pr where pr.sid = any(sids) order by pr.sid loop
    if p.id = auth.uid() then continue; end if;
    if p.role <> 'student' and not public.is_admin() then continue; end if;
    sid := p.sid; name := p.name; code := admin_private.issue_one(p.id);
    return next;
  end loop;
end $$;

-- ───────── 교사: 계정 상태 보기 ─────────
create or replace function public.account_states()
returns table(sid text, name text, cls int, role text, state text)
language sql stable security definer set search_path = public as $$
  select pr.sid, pr.name, pr.cls, pr.role,
    case when sc.user_id is null then 'none'
         when sc.code_hash is not null and sc.tries >= 5 then 'locked'
         when sc.code_hash is not null then 'code'
         when sc.pw_set_at is not null then 'done'
         else 'none' end
  from public.profiles pr left join admin_private.setup_codes sc on sc.user_id = pr.id
  where public.is_teacher() and (pr.role = 'student' or public.is_admin())
  order by pr.role desc, pr.sid
$$;

-- ───────── 학생: 비밀번호 만들기 (로그인 전이라 anon도 호출) ─────────
create or replace function public.claim_account(p_sid text, p_code text, p_pw text)
returns text
language plpgsql volatile security definer set search_path = public, extensions as $$
declare uid uuid; r admin_private.setup_codes;
begin
  if p_pw is null or length(p_pw) < 8 or length(p_pw) > 72 then raise exception 'weak_password'; end if;
  select id into uid from public.profiles where sid = lower(trim(p_sid));
  if uid is null then raise exception 'bad_code'; end if;            -- 학번이 없는지 코드가 틀렸는지 밝히지 않음
  select * into r from admin_private.setup_codes where user_id = uid for update;
  if r.user_id is null or r.code_hash is null then raise exception 'bad_code'; end if;
  if r.tries >= 5 then raise exception 'code_locked'; end if;
  if crypt(upper(trim(p_code)), r.code_hash) <> r.code_hash then
    update admin_private.setup_codes set tries = tries + 1 where user_id = uid;
    return case when r.tries + 1 >= 5 then 'locked' else 'bad:' || (r.tries + 1) end;  -- 예외 대신 반환해야 횟수가 저장됨
  end if;
  update auth.users set encrypted_password = crypt(p_pw, gen_salt('bf')), updated_at = now() where id = uid;
  update admin_private.setup_codes set code_hash = null, tries = 0, pw_set_at = now() where user_id = uid;
  return 'ok';
end $$;

-- ───────── 버전·변경 기록 (관리자만 보임) ─────────
create table if not exists public.app_versions (
  version    text primary key,
  released   date not null,
  status     text not null default '운영 중',
  size       text not null default '',
  items      text[] not null default '{}'
);
alter table public.app_versions enable row level security;
drop policy if exists p_versions_admin on public.app_versions;
create policy p_versions_admin on public.app_versions for select to authenticated using (public.is_admin());

insert into public.app_versions(version, released, status, size, items) values
 ('1.0.0', '2026-12-04', '이전 버전', '첫 배포', array[
   '인산정진로상담부 첫 배포 (상담 예약, 진로수업, 학습과제, 우리반)',
   '계정 163개(교사 1, 학생 162) 생성, 공개 가입 차단',
   'DB 접근 권한(schema_grants.sql) 정리']),
 ('1.1.0', '2026-12-04', '운영 중', '중간 (화면 3개, DB 함수 4개, 표 2개 추가)', array[
   '학생이 학번 + 일회용 코드로 본인 확인 후 비밀번호를 직접 만듦',
   '교사 "학생 계정" 메뉴: 학생별 일회용 코드 발급·재발급(=비밀번호 초기화)·인쇄',
   '코드 5번 틀리면 잠김 → 교사가 재발급해야 풀림',
   '관리자 화면 추가: 버전·변경 기록, 교사 계정 관리 (관리자만 보임)',
   '관리자가 정해 두던 초기 비밀번호 방식 폐지'])
on conflict (version) do update set released = excluded.released, status = excluded.status, size = excluded.size, items = excluded.items;

-- ───────── 권한 ─────────
revoke all on function admin_private.new_code(), admin_private.issue_one(uuid) from public, anon, authenticated;
revoke all on function public.issue_setup_codes(text[]), public.account_states(), public.claim_account(text, text, text), public.is_admin() from public;
grant execute on function public.issue_setup_codes(text[]), public.account_states(), public.is_admin() to authenticated;
grant execute on function public.claim_account(text, text, text) to anon, authenticated;
grant select on public.app_versions to authenticated;
revoke all on public.app_versions from anon;

-- ───────── 처음 한 번: 관리자(교사) 코드 직접 받기 ─────────
-- 교사 계정도 비밀번호가 없으니, SQL Editor에서 아래 한 줄을 직접 실행해 코드를 받으세요(결과는 이 화면에만 보임):
--   select admin_private.issue_one(id) as teacher_code from public.profiles where sid = 'teacher';
-- 그 다음 앱 로그인 화면 → "비밀번호 만들기" → 학번 칸에 teacher, 코드, 새 비밀번호.
