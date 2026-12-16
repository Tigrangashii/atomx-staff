-- Phase D1 capacity rules + RLS with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid;
  v_dep jsonb; v_a jsonb; v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select id into v_project from public.projects where is_active order by created_at limit 1;
  begin
    set local role service_role;
    begin perform public.capacity_save_department(v_user, '[TEST] Dep'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot create departments','pass',v_msg='42501','detail',v_msg);
    v_dep := public.capacity_save_department(v_manager, '[TEST] Inxhinieri');
    results := results || jsonb_build_object('check','HR creates a department','pass',v_dep->>'id' is not null,'detail',v_dep->>'name');
    begin perform public.capacity_save_department(v_owner, '[test] inxhinieri'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','duplicate department rejected','pass',v_msg='PT409','detail',v_msg);

    perform public.capacity_save_person(v_manager, v_user, (v_dep->>'id')::uuid, 40, array[1,2,3,4,5]::smallint[]);
    results := results || jsonb_build_object('check','HR sets department and schedule','pass',
      exists(select 1 from public.work_schedules where profile_id=v_user and weekly_hours=40)
      and (select department_id from public.profiles where id=v_user)=(v_dep->>'id')::uuid,'detail',null);
    begin perform public.capacity_save_person(v_manager, v_user, null, 120, array[1]::smallint[]); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','impossible weekly hours rejected','pass',v_msg='22023','detail',v_msg);
    begin perform public.capacity_save_person(v_user, v_user, null, 10, array[1]::smallint[]); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot change own schedule','pass',v_msg='42501','detail',v_msg);

    perform public.capacity_set_skill(v_manager, v_user, '[TEST] Vue', 4::smallint);
    perform public.capacity_set_skill(v_manager, v_user, '[test] vue', 5::smallint);
    select count(*) into v_count from public.profile_skills where profile_id=v_user;
    results := results || jsonb_build_object('check','skill names are not duplicated by case','pass',v_count=1,'detail',v_count);
    perform public.capacity_save_person(v_manager, v_user, (v_dep->>'id')::uuid, null, null);
    results := results || jsonb_build_object('check','empty hours make capacity unknown again','pass',
      not exists(select 1 from public.work_schedules where profile_id=v_user),'detail',null);
    perform public.capacity_save_person(v_manager, v_user, (v_dep->>'id')::uuid, 40, array[1,2,3,4,5]::smallint[]);

    begin perform public.capacity_add_allocation(v_manager, v_user, v_project, 50::smallint, current_date, current_date+30); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','only Director allocates','pass',v_msg='42501','detail',v_msg);
    v_a := public.capacity_add_allocation(v_owner, v_user, v_project, 50::smallint, current_date, current_date+30);
    results := results || jsonb_build_object('check','Director allocates a project member','pass',v_a->>'id' is not null,'detail',v_a->>'percent');
    begin perform public.capacity_add_allocation(v_owner, v_user, v_project, 20::smallint, current_date+10, current_date+40); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','overlapping allocation on same project rejected','pass',v_msg='PT409','detail',v_msg);
    perform public.capacity_save_person(v_owner, v_manager, null, 40, array[1,2,3,4,5]::smallint[]);
    reset role;

    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.work_schedules;
    results := results || jsonb_build_object('check','employee sees only own schedule','pass',v_count=1,'detail',v_count);
    select count(*) into v_count from public.allocations;
    results := results || jsonb_build_object('check','employee sees own allocation','pass',v_count=1,'detail',v_count);
    begin update public.work_schedules set weekly_hours=1; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot write directly','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.work_schedules;
    results := results || jsonb_build_object('check','HR sees every schedule','pass',v_count=2,'detail',v_count);
    execute 'reset role';

    set local role service_role;
    begin delete from public.allocations where id=(v_a->>'id')::uuid and false; perform public.capacity_remove_allocation(v_owner,(v_a->>'id')::uuid); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','Director removes allocation','pass',v_msg='ALLOWED','detail',v_msg);
    delete from public.project_assignments where project_id=v_project and user_id=v_user;
    begin perform public.capacity_add_allocation(v_owner, v_user, v_project, 50::smallint, current_date, current_date+5); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','non-member cannot be allocated','pass',v_msg='22023','detail',v_msg);
    reset role;
    raise exception 'ROLLBACK_TEST';
  exception when others then v_state := sqlerrm;
  end;
  if v_state <> 'ROLLBACK_TEST' then
    results := results || jsonb_build_object('check','no unexpected error','pass',false,'detail',v_state);
  end if;
  perform set_config('atomx.test_results', results::text, false);
end
$test$;
select r->>'check' as "check", (r->>'pass')::boolean as pass, r->>'detail' as detail
from jsonb_array_elements(current_setting('atomx.test_results')::jsonb) r;
