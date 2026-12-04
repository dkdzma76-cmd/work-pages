-- 인산정진로상담부 v1.2.0 : 관리자 계정 admin(기본 비밀번호 0000), teacher 계정 삭제, 관리자가 학생 관리
-- schema_v3_selfpw.sql 다음에 실행. 여러 번 실행해도 안전합니다(이미 admin이면 비밀번호는 다시 0000으로 바뀌지 않음).

create extension if not exists pgcrypto with schema extensions;

-- 역할에 admin 추가
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check check (role in ('student','teacher','admin'));

-- teacher 계정을 admin 계정으로 바꿈 (teacher 아이디는 없어짐. 교사 페이지는 나중에 교사 계정을 만들 때를 위해 앱에 남겨 둠)
do $$
declare uid uuid;
begin
  select id into uid from public.profiles where sid = 'teacher';
  if uid is not null then
    update public.profiles set sid = 'admin', name = '관리자', role = 'admin', is_admin = true, cls = null where id = uid;
    update auth.users set email = 'admin@insanjeong.example.com',
      encrypted_password = extensions.crypt('0000', extensions.gen_salt('bf')), updated_at = now()
      where id = uid;
    update auth.identities set provider_id = uid::text,
      identity_data = jsonb_set(coalesce(identity_data, '{}'::jsonb), '{email}', to_jsonb('admin@insanjeong.example.com'::text))
      where user_id = uid and provider = 'email';
    delete from admin_private.setup_codes where user_id = uid;
    delete from auth.refresh_tokens where user_id = uid::text;
    delete from auth.sessions where user_id = uid;
  end if;
end $$;

-- 관리자도 학생 계정 관리 가능
create or replace function public.issue_setup_codes(sids text[])
returns table(sid text, name text, code text)
language plpgsql volatile security definer set search_path = public, extensions as $$
declare p record;
begin
  if not (public.is_teacher() or public.is_admin()) then raise exception 'not_allowed'; end if;
  for p in select pr.id, pr.sid, pr.name, pr.role from public.profiles pr where pr.sid = any(sids) order by pr.sid loop
    if p.id = auth.uid() then continue; end if;
    if p.role = 'admin' then continue; end if;                                  -- 관리자 계정은 코드로 초기화하지 않음
    if p.role <> 'student' and not public.is_admin() then continue; end if;     -- 교사 계정은 관리자만
    sid := p.sid; name := p.name; code := admin_private.issue_one(p.id);
    return next;
  end loop;
end $$;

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
  where (public.is_teacher() and pr.role = 'student') or public.is_admin()
  order by pr.role desc, pr.sid
$$;

-- 버전 기록
update public.app_versions set status = '이전 버전' where version = '1.1.0';
insert into public.app_versions(version, released, status, size, items) values
 ('1.2.0', '2026-12-04', '운영 중', '작음 (관리자 로그인·학생 관리 이동, 교사 계정 삭제)', array[
   '관리자 계정 admin 추가, 기본 비밀번호 0000 (로그인 후 "내정보"에서 변경 권장)',
   '관리자 화면에서 학생 관리(일회용 코드 발급·재발급·인쇄) 가능',
   'teacher 계정 삭제(admin으로 전환). 교사 페이지는 나중에 교사 계정을 만들 때를 위해 화면만 보관'])
on conflict (version) do update set status = excluded.status, size = excluded.size, items = excluded.items;
