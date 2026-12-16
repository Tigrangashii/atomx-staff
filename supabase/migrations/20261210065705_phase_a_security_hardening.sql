-- Phase A: resolve Supabase security advisor findings without changing behavior.
-- Additive/privilege-only: no table, row or policy is altered.
-- Rollback: `grant execute on function <fn> to public;` and `alter function <fn> reset search_path;`
begin;
set local lock_timeout = '5s';

-- Trigger helpers: pin search_path (lint 0011).
alter function public.set_updated_at() set search_path = pg_catalog, public;
alter function public.company_settings_set_updated_at() set search_path = pg_catalog, public;

-- RLS helpers are SECURITY DEFINER. Every policy that calls them targets
-- `authenticated` (verified 2026-12-10), so anonymous callers never need them.
revoke execute on function public.current_user_role() from public, anon;
revoke execute on function public.is_owner() from public, anon;
grant execute on function public.current_user_role() to authenticated, service_role;
grant execute on function public.is_owner() to authenticated, service_role;

-- Auth trigger only: never callable through /rest/v1/rpc. Triggers do not need
-- EXECUTE for the session role that fires them.
revoke execute on function public.handle_new_user() from public, anon, authenticated;

notify pgrst, 'reload schema';
commit;
