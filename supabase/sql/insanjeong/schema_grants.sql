-- 인산정진로상담부 : API 권한 (schema.sql → schema_v2.sql 다음에 실행. 여러 번 실행해도 안전)
-- 새 Supabase 프로젝트는 표에 API 권한을 자동으로 주지 않을 수 있습니다("Grant API access to new tables automatically" 꺼짐).
-- 실제로 누가 무엇을 볼 수 있는지는 RLS 정책이 정합니다. 여기서는 로그인 사용자(authenticated)가 RLS 검사를 받을 수 있게 문만 열어 줍니다.

grant usage on schema public to authenticated, service_role;

grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;

-- 앱(브라우저)에서 직접 다루면 안 되는 표는 다시 닫기 (함수로만 접근)
revoke all on public.ai_usage, public.gallery_stamps from authenticated;

-- RLS 정책에서 쓰는 함수
grant execute on function public.is_teacher(), public.kst_today() to authenticated;

-- 비로그인(anon)은 계속 차단
revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;
