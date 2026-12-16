-- Phase A RLS/privilege regression against the real DEV identities.
-- Leaves no data behind: every write runs in a sub-block that is always rolled back.
-- Run on DEV only (e.g. via the Supabase SQL editor or MCP execute_sql):
-- the final SELECT returns one row per check with pass=true/false.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid;
  v_total_profiles int; v_assigned_active int; v_total_assignments int;
  v_count int; v_msg text;
  results jsonb := '[]'::jsonb;

begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  if v_owner is null or v_manager is null or v_user is null then
    raise exception 'DEV must contain an active owner, manager and user';
  end if;
  select count(*) into v_total_profiles from public.profiles;
  select count(*) into v_total_assignments from public.project_assignments;
  select count(*) into v_assigned_active from public.projects p
    where p.is_active and exists (select 1 from public.project_assignments a where a.project_id=p.id and a.user_id=v_user);

  ------------------------------------------------------------------ user
  perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
  perform set_config('role','authenticated', true);

  select count(*) into v_count from public.profiles;
  results := results || jsonb_build_object('check','user sees only own profile','pass',v_count=1,'detail',v_count);

  select count(*) into v_count from public.projects;
  results := results || jsonb_build_object('check','user sees only assigned active projects','pass',v_count=v_assigned_active,'detail',v_count);

  select count(*) into v_count from public.notifications where user_id<>v_user;
  results := results || jsonb_build_object('check','user cannot read others notifications','pass',v_count=0,'detail',v_count);

  begin
    update public.profiles set role='owner' where id=v_user;
    get diagnostics v_count = row_count;
    raise exception 'ROWS:%', v_count;
  exception when others then v_msg := sqlerrm; end;
  results := results || jsonb_build_object('check','user cannot promote own role','pass',v_msg not like 'ROWS:1%','detail',v_msg);

  begin
    insert into public.projects(name) values ('[TEST] rls');
    raise exception 'ALLOWED';
  exception when others then v_msg := sqlerrm; end;
  results := results || jsonb_build_object('check','user cannot create project','pass',v_msg<>'ALLOWED','detail',v_msg);

  ------------------------------------------------------------------ manager (HR)
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
  perform set_config('role','authenticated', true);

  select count(*) into v_count from public.profiles;
  results := results || jsonb_build_object('check','HR sees all profiles','pass',v_count=v_total_profiles,'detail',v_count);

  begin
    insert into public.projects(name) values ('[TEST] rls');
    raise exception 'ALLOWED';
  exception when others then v_msg := sqlerrm; end;
  results := results || jsonb_build_object('check','HR cannot create project','pass',v_msg<>'ALLOWED','detail',v_msg);

  begin
    insert into public.project_assignments(project_id,user_id)
      select id, v_manager from public.projects limit 1;
    get diagnostics v_count = row_count;
    raise exception 'ROWS:%', v_count;
  exception when others then v_msg := sqlerrm; end;
  results := results || jsonb_build_object('check','HR cannot assign projects','pass',v_msg not like 'ROWS:1%','detail',v_msg);

  ------------------------------------------------------------------ owner (Director)
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',v_owner,'role','authenticated')::text, true);
  perform set_config('role','authenticated', true);

  select count(*) into v_count from public.project_assignments;
  results := results || jsonb_build_object('check','Director sees all assignments','pass',v_count=v_total_assignments,'detail',v_count);

  begin
    insert into public.projects(name) values ('[TEST] rls');
    raise exception 'ALLOWED';
  exception when others then v_msg := sqlerrm; end;
  results := results || jsonb_build_object('check','Director can create project (rolled back)','pass',v_msg='ALLOWED','detail',v_msg);

  ------------------------------------------------------------------ anon
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('role','anon')::text, true);
  perform set_config('role','anon', true);

  begin
    perform public.current_user_role();
    v_msg := 'ALLOWED';
  exception when others then v_msg := sqlerrm; end;
  results := results || jsonb_build_object('check','anon cannot execute current_user_role','pass',v_msg<>'ALLOWED','detail',v_msg);

  begin
    select count(*) into v_count from public.profiles;
    v_msg := 'ROWS:' || v_count;
  exception when others then v_msg := sqlerrm; end;
  results := results || jsonb_build_object('check','anon reads no profiles','pass',v_msg='ROWS:0' or v_msg like '%permission denied%','detail',v_msg);

  execute 'reset role';
  perform set_config('atomx.test_results', results::text, false);
end
$test$;

select r->>'check' as "check", (r->>'pass')::boolean as pass, r->>'detail' as detail
from jsonb_array_elements(current_setting('atomx.test_results')::jsonb) r;
