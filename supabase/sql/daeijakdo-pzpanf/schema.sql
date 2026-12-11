-- 낱말 지도로 걷는 대이작도 (daeijakdo-pzpanf) v1.0.0
-- jinro-compass 프로젝트 SQL Editor에서 한 번 실행합니다. 여러 번 실행해도 안전합니다.
-- 표·함수는 모두 daeijakdo_pzpanf_ 접두어. 표는 직접 읽고 쓸 수 없고(RLS 켜고 정책 없음, 권한 회수),
-- 아래 함수로만 접근합니다. 학생은 로그인 계정 없이 반 코드·이름·직접 만든 4자리 비밀번호를 씁니다.
-- 관리자 = 인산정 관리자 계정(public.is_admin()). 교사 = 관리자가 정한 교사 코드.

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.daeijakdo_pzpanf_students (
  id bigint generated always as identity primary key,
  cls text not null,
  name text not null,
  pin_hash text,
  fails int not null default 0,
  locked_until timestamptz,
  state jsonb not null default '{}'::jsonb,
  summary jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz,
  unique (cls, name)
);

create table if not exists public.daeijakdo_pzpanf_settings (
  id int primary key default 1 check (id = 1),
  teacher_hash text,
  class_codes text[] not null default '{}',
  t_fails int not null default 0,
  t_locked_until timestamptz
);
insert into public.daeijakdo_pzpanf_settings (id) values (1) on conflict do nothing;

create table if not exists public.daeijakdo_pzpanf_versions (
  version text primary key,
  released date not null,
  status text not null,
  items text[] not null
);

alter table public.daeijakdo_pzpanf_students enable row level security;
alter table public.daeijakdo_pzpanf_settings enable row level security;
alter table public.daeijakdo_pzpanf_versions enable row level security;
revoke all on public.daeijakdo_pzpanf_students, public.daeijakdo_pzpanf_settings, public.daeijakdo_pzpanf_versions from anon, authenticated;

-- 버전 기록(관리자 화면에서만 보임)
insert into public.daeijakdo_pzpanf_versions (version, released, status, items) values
 ('0.1.0', '2026-12-11', '이전 버전', array['첫 데모: 학생·교사·관리자 화면, 가짜 데이터']),
 ('1.0.0', '2026-12-11', '현재 버전', array[
   '정식 배포: Supabase에 학생 답 저장',
   '학생: 반 코드·번호와 이름·직접 만든 4자리 비밀번호, 5번 틀리면 10분 잠금',
   '교사: 관리자가 정한 교사 코드로 진행률·채점·답 보기·비밀번호 초기화',
   '관리자: 인산정 관리자 계정으로 로그인, 학생 삭제, 교사 코드·반 코드 설정, 버전 기록'])
on conflict (version) do update set status = excluded.status, items = excluded.items;

-- 내부 도우미 ------------------------------------------------------------
create or replace function public.daeijakdo_pzpanf__bad(msg text, code text default null)
returns jsonb language sql immutable as $$
  select jsonb_strip_nulls(jsonb_build_object('ok', false, 'msg', msg, 'code', code))
$$;

-- 학생 확인: 맞으면 null, 아니면 오류 jsonb
create or replace function public.daeijakdo_pzpanf__check_student(p_cls text, p_name text, p_pin text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare s public.daeijakdo_pzpanf_students; codes text[];
begin
  if coalesce(trim(p_cls), '') = '' or length(p_cls) > 20 then return public.daeijakdo_pzpanf__bad('반 코드를 확인해 주세요.'); end if;
  if coalesce(trim(p_name), '') = '' or length(p_name) > 20 then return public.daeijakdo_pzpanf__bad('이름을 20자 안으로 적어 주세요.'); end if;
  if p_pin !~ '^\d{4}$' then return public.daeijakdo_pzpanf__bad('비밀번호는 숫자 4자리예요.'); end if;
  select class_codes into codes from public.daeijakdo_pzpanf_settings where id = 1;
  if cardinality(codes) > 0 and not (p_cls = any(codes)) then return public.daeijakdo_pzpanf__bad('없는 반 코드예요. 선생님께 확인해 주세요.'); end if;
  select * into s from public.daeijakdo_pzpanf_students where cls = p_cls and name = p_name for update;
  if not found or s.pin_hash is null then
    return public.daeijakdo_pzpanf__bad('처음 들어왔어요. 내가 쓸 비밀번호를 한 번 더 넣어 확인해 주세요.', 'set_pin');
  end if;
  if s.locked_until is not null and s.locked_until > now() then
    return public.daeijakdo_pzpanf__bad('비밀번호를 여러 번 틀려 10분 동안 잠겼어요. 잠시 뒤 다시 해 보거나 선생님께 말씀드려요.');
  end if;
  if extensions.crypt(p_pin, s.pin_hash) <> s.pin_hash then
    update public.daeijakdo_pzpanf_students
       set fails = case when fails + 1 >= 5 then 0 else fails + 1 end,
           locked_until = case when fails + 1 >= 5 then now() + interval '10 minutes' else locked_until end
     where id = s.id;
    return public.daeijakdo_pzpanf__bad('비밀번호가 맞지 않아요. 잊었다면 선생님께 초기화를 부탁해요.');
  end if;
  if s.fails <> 0 then update public.daeijakdo_pzpanf_students set fails = 0 where id = s.id; end if;
  return null;
end $$;

-- 교사·관리자 확인: 'admin' / 'teacher' / null
create or replace function public.daeijakdo_pzpanf__staff(p_auth jsonb)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare st public.daeijakdo_pzpanf_settings;
begin
  if p_auth->>'role' = 'admin' then
    if public.is_admin() then return 'admin'; end if;
    return null;
  end if;
  if p_auth->>'role' = 'teacher' then
    select * into st from public.daeijakdo_pzpanf_settings where id = 1 for update;
    if st.teacher_hash is null then return null; end if;
    if st.t_locked_until is not null and st.t_locked_until > now() then return null; end if;
    if extensions.crypt(coalesce(p_auth->>'code', ''), st.teacher_hash) = st.teacher_hash then
      if st.t_fails <> 0 then update public.daeijakdo_pzpanf_settings set t_fails = 0 where id = 1; end if;
      return 'teacher';
    end if;
    update public.daeijakdo_pzpanf_settings
       set t_fails = case when t_fails + 1 >= 10 then 0 else t_fails + 1 end,
           t_locked_until = case when t_fails + 1 >= 10 then now() + interval '10 minutes' else t_locked_until end
     where id = 1;
  end if;
  return null;
end $$;

-- 학생 ------------------------------------------------------------------
create or replace function public.daeijakdo_pzpanf_student_login(p_cls text, p_name text, p_pin text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e jsonb; st jsonb;
begin
  p_cls := trim(p_cls); p_name := regexp_replace(trim(p_name), '\s+', ' ', 'g');
  e := public.daeijakdo_pzpanf__check_student(p_cls, p_name, p_pin);
  if e is not null then return e; end if;
  select state into st from public.daeijakdo_pzpanf_students where cls = p_cls and name = p_name;
  return jsonb_build_object('ok', true, 'state', st);
end $$;

create or replace function public.daeijakdo_pzpanf_student_set_pin(p_cls text, p_name text, p_pin text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e jsonb; s public.daeijakdo_pzpanf_students;
begin
  p_cls := trim(p_cls); p_name := regexp_replace(trim(p_name), '\s+', ' ', 'g');
  e := public.daeijakdo_pzpanf__check_student(p_cls, p_name, p_pin);
  if e is null then return public.daeijakdo_pzpanf__bad('이미 비밀번호가 있어요. 그 비밀번호로 들어가요.'); end if;
  if coalesce(e->>'code', '') <> 'set_pin' then return e; end if;
  select * into s from public.daeijakdo_pzpanf_students where cls = p_cls and name = p_name for update;
  if found then
    update public.daeijakdo_pzpanf_students set pin_hash = extensions.crypt(p_pin, extensions.gen_salt('bf', 8)), fails = 0, locked_until = null where id = s.id;
    return jsonb_build_object('ok', true, 'isNew', false, 'state', s.state);
  end if;
  insert into public.daeijakdo_pzpanf_students (cls, name, pin_hash) values (p_cls, p_name, extensions.crypt(p_pin, extensions.gen_salt('bf', 8)));
  return jsonb_build_object('ok', true, 'isNew', true, 'state', '{}'::jsonb);
end $$;

create or replace function public.daeijakdo_pzpanf_student_save(p_cls text, p_name text, p_pin text, p_state jsonb, p_summary jsonb)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e jsonb; t timestamptz := now();
begin
  p_cls := trim(p_cls); p_name := regexp_replace(trim(p_name), '\s+', ' ', 'g');
  e := public.daeijakdo_pzpanf__check_student(p_cls, p_name, p_pin);
  if e is not null then return public.daeijakdo_pzpanf__bad('다시 로그인해 주세요.'); end if;
  if octet_length(p_state::text) > 100000 or octet_length(p_summary::text) > 20000 then return public.daeijakdo_pzpanf__bad('답이 너무 길어 저장하지 못했어요.'); end if;
  update public.daeijakdo_pzpanf_students set state = coalesce(p_state, '{}'::jsonb), summary = coalesce(p_summary, '{}'::jsonb), updated_at = t
   where cls = p_cls and name = p_name;
  return jsonb_build_object('ok', true, 'savedAt', t);
end $$;

-- 교사·관리자 --------------------------------------------------------------
create or replace function public.daeijakdo_pzpanf_teacher_check(p_auth jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare has_code boolean;
begin
  if public.daeijakdo_pzpanf__staff(p_auth) is not null then return jsonb_build_object('ok', true); end if;
  select teacher_hash is not null into has_code from public.daeijakdo_pzpanf_settings where id = 1;
  if not has_code then return public.daeijakdo_pzpanf__bad('관리자가 아직 교사 코드를 정하지 않았어요.'); end if;
  return public.daeijakdo_pzpanf__bad('교사 코드가 맞지 않아요. (여러 번 틀리면 10분 잠겨요)');
end $$;

create or replace function public.daeijakdo_pzpanf_staff_list(p_auth jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if public.daeijakdo_pzpanf__staff(p_auth) is null then return public.daeijakdo_pzpanf__bad('권한이 없어요. 다시 들어와 주세요.'); end if;
  return jsonb_build_object('ok', true, 'rows', coalesce((
    select jsonb_agg(jsonb_build_object(
      'cls', s.cls, 'name', s.name, 'pinSet', s.pin_hash is not null, 'updated', s.updated_at,
      'total', coalesce((select round(avg(case when (s.summary->'progress'->>k) ~ '^\d{1,3}(\.\d+)?$' then (s.summary->'progress'->>k)::numeric else 0 end)) from unnest(array['warm','p1','p2','p3','p4','p5','end']) k), 0),
      'progress', coalesce(s.summary->'progress', '{}'::jsonb), 'score', coalesce(s.summary->>'score', ''), 'essay', coalesce(s.summary->>'essay', ''))
      order by s.cls, s.name)
    from public.daeijakdo_pzpanf_students s), '[]'::jsonb));
end $$;

create or replace function public.daeijakdo_pzpanf_staff_get(p_auth jsonb, p_cls text, p_name text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare st jsonb;
begin
  if public.daeijakdo_pzpanf__staff(p_auth) is null then return public.daeijakdo_pzpanf__bad('권한이 없어요. 다시 들어와 주세요.'); end if;
  select state into st from public.daeijakdo_pzpanf_students where cls = p_cls and name = p_name;
  if not found then return public.daeijakdo_pzpanf__bad('학생을 찾지 못했어요.'); end if;
  return jsonb_build_object('ok', true, 'state', st);
end $$;

create or replace function public.daeijakdo_pzpanf_staff_reset_pin(p_auth jsonb, p_cls text, p_name text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if public.daeijakdo_pzpanf__staff(p_auth) is null then return public.daeijakdo_pzpanf__bad('권한이 없어요. 다시 들어와 주세요.'); end if;
  update public.daeijakdo_pzpanf_students set pin_hash = null, fails = 0, locked_until = null where cls = p_cls and name = p_name;
  if not found then return public.daeijakdo_pzpanf__bad('학생을 찾지 못했어요.'); end if;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.daeijakdo_pzpanf_admin_delete(p_auth jsonb, p_cls text, p_name text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if coalesce(public.daeijakdo_pzpanf__staff(p_auth), '') <> 'admin' then return public.daeijakdo_pzpanf__bad('관리자만 지울 수 있어요.'); end if;
  delete from public.daeijakdo_pzpanf_students where cls = p_cls and name = p_name;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.daeijakdo_pzpanf_admin_info(p_auth jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if coalesce(public.daeijakdo_pzpanf__staff(p_auth), '') <> 'admin' then return public.daeijakdo_pzpanf__bad('관리자만 볼 수 있어요.'); end if;
  return jsonb_build_object('ok', true,
    'classCodes', (select to_jsonb(class_codes) from public.daeijakdo_pzpanf_settings where id = 1),
    'hasTeacherCode', (select teacher_hash is not null from public.daeijakdo_pzpanf_settings where id = 1),
    'version', (select version from public.daeijakdo_pzpanf_versions where status = '현재 버전' order by released desc, version desc limit 1),
    'changelog', coalesce((select jsonb_agg(jsonb_build_object('version', version, 'date', to_char(released, 'YYYY-MM-DD'), 'items', to_jsonb(items)) order by released desc, version desc) from public.daeijakdo_pzpanf_versions), '[]'::jsonb));
end $$;

create or replace function public.daeijakdo_pzpanf_admin_save(p_auth jsonb, p_teacher_code text, p_class_codes text[])
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin
  if coalesce(public.daeijakdo_pzpanf__staff(p_auth), '') <> 'admin' then return public.daeijakdo_pzpanf__bad('관리자만 바꿀 수 있어요.'); end if;
  if p_teacher_code is not null and length(p_teacher_code) < 6 then return public.daeijakdo_pzpanf__bad('교사 코드는 6자 이상이에요.'); end if;
  update public.daeijakdo_pzpanf_settings
     set class_codes = coalesce((select array_agg(distinct trim(c)) from unnest(p_class_codes) c where trim(c) <> ''), '{}'),
         teacher_hash = case when p_teacher_code is null then teacher_hash else extensions.crypt(p_teacher_code, extensions.gen_salt('bf', 8)) end,
         t_fails = 0, t_locked_until = null
   where id = 1;
  return jsonb_build_object('ok', true);
end $$;

-- 권한: 내부 도우미는 막고, 화면에서 부르는 함수만 엽니다.
revoke all on function public.daeijakdo_pzpanf__bad(text, text), public.daeijakdo_pzpanf__check_student(text, text, text), public.daeijakdo_pzpanf__staff(jsonb) from public, anon, authenticated;
revoke all on function
  public.daeijakdo_pzpanf_student_login(text, text, text), public.daeijakdo_pzpanf_student_set_pin(text, text, text),
  public.daeijakdo_pzpanf_student_save(text, text, text, jsonb, jsonb), public.daeijakdo_pzpanf_teacher_check(jsonb),
  public.daeijakdo_pzpanf_staff_list(jsonb), public.daeijakdo_pzpanf_staff_get(jsonb, text, text),
  public.daeijakdo_pzpanf_staff_reset_pin(jsonb, text, text), public.daeijakdo_pzpanf_admin_delete(jsonb, text, text),
  public.daeijakdo_pzpanf_admin_info(jsonb), public.daeijakdo_pzpanf_admin_save(jsonb, text, text[]) from public;
grant execute on function
  public.daeijakdo_pzpanf_student_login(text, text, text), public.daeijakdo_pzpanf_student_set_pin(text, text, text),
  public.daeijakdo_pzpanf_student_save(text, text, text, jsonb, jsonb), public.daeijakdo_pzpanf_teacher_check(jsonb),
  public.daeijakdo_pzpanf_staff_list(jsonb), public.daeijakdo_pzpanf_staff_get(jsonb, text, text),
  public.daeijakdo_pzpanf_staff_reset_pin(jsonb, text, text), public.daeijakdo_pzpanf_admin_delete(jsonb, text, text),
  public.daeijakdo_pzpanf_admin_info(jsonb), public.daeijakdo_pzpanf_admin_save(jsonb, text, text[]) to anon, authenticated;

notify pgrst, 'reload schema';
