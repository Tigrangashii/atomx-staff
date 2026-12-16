-- D2 employee costs and skill needs with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid; v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select project_id into v_project from public.project_assignments where user_id=v_user limit 1;
  begin
    set local role service_role;
    begin perform public.capacity_set_cost(v_manager, v_user, 1500, 'EUR'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot set employment costs','pass',v_msg='42501','detail',v_msg);
    begin perform public.capacity_set_cost(v_owner, v_user, -5, 'EUR'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','cost must be positive','pass',v_msg='22023','detail',v_msg);
    perform public.capacity_set_cost(v_owner, v_user, 1500, 'EUR');
    results := results || jsonb_build_object('check','Director sets a cost','pass',
      (select monthly_cost=1500 from public.employee_costs where profile_id=v_user),'detail',null);
    results := results || jsonb_build_object('check','audit does not contain the amount','pass',
      not exists(select 1 from public.business_events where entity_id=v_user and action='cost_updated' and details::text like '%1500%'),'detail',null);
    perform public.capacity_set_skill_need(v_owner, v_project, '[TEST] Aftësi', 3::smallint);
    results := results || jsonb_build_object('check','Director records a needed skill','pass',
      exists(select 1 from public.project_skill_needs n join public.skills s on s.id=n.skill_id where s.name='[TEST] Aftësi' and n.min_level=3),'detail',null);

    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_manager,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.employee_costs;
    results := results || jsonb_build_object('check','HR cannot read costs','pass',v_count=0,'detail',v_count);
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_user,'role','authenticated')::text, true);
    select count(*) into v_count from public.employee_costs;
    results := results || jsonb_build_object('check','employee cannot read costs, not even their own','pass',v_count=0,'detail',v_count);
    begin insert into public.employee_costs(profile_id,monthly_cost,currency) values (v_user,1,'EUR'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','no direct writes','pass',v_msg='42501','detail',v_msg);
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_owner,'role','authenticated')::text, true);
    select count(*) into v_count from public.employee_costs;
    results := results || jsonb_build_object('check','Director reads costs','pass',v_count>=1,'detail',v_count);
    execute 'reset role';
    set local role service_role;
    perform public.capacity_set_cost(v_owner, v_user, null, null);
    perform public.capacity_set_skill_need(v_owner, v_project, '[TEST] Aftësi', null);
    results := results || jsonb_build_object('check','both can be removed','pass',
      not exists(select 1 from public.employee_costs where profile_id=v_user)
      and not exists(select 1 from public.project_skill_needs n join public.skills s on s.id=n.skill_id where s.name='[TEST] Aftësi'),'detail',null);
    execute 'reset role';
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
