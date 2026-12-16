-- Phase B2: classification + objective/project links with the real DEV identities.
-- Everything inside the sub-block is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid;
  v_period uuid; v_obj jsonb; v_res jsonb;
  v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select id into v_project from public.projects where is_active order by created_at limit 1;
  begin
    begin perform public.project_set_type(v_manager, v_project, 'internal_saas'); v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot classify','pass',v_msg='42501','detail',v_msg);

    begin perform public.project_set_type(v_owner, v_project, 'bogus'); v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','unknown type rejected','pass',v_msg='22023','detail',v_msg);

    v_res := public.project_set_type(v_owner, v_project, 'internal_saas');
    results := results || jsonb_build_object('check','Director classifies and confirms','pass',
      v_res->>'project_type'='internal_saas' and (v_res->>'type_confirmed')::boolean,'detail',v_res->>'project_type');

    v_period := (public.okr_save_period(v_owner, null, 'annual', '[TEST] 2032', '2032-01-01', '2032-12-31', null)->>'id')::uuid;
    v_obj := public.okr_save_objective(v_owner, null, 0, jsonb_build_object(
      'period_id', v_period, 'level','company','owner_id', v_user, 'title','[TEST] Objektiv'));
    v_res := public.project_link_objective(v_owner, v_project, (v_obj->>'id')::uuid, 'ndihmon');
    results := results || jsonb_build_object('check','Director links objective','pass',v_res->>'project_id'=v_project::text,'detail',null);

    begin perform public.project_link_objective(v_manager, v_project, (v_obj->>'id')::uuid, null); v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot link','pass',v_msg='42501','detail',v_msg);

    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.objective_project_links where project_id=v_project;
    results := results || jsonb_build_object('check','employee cannot see link to a draft objective','pass',v_count=0,'detail',v_count);
    begin insert into public.objective_project_links(objective_id,project_id) values ((v_obj->>'id')::uuid, v_project); v_msg:='ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot write links directly','pass',v_msg='42501','detail',v_msg);
    begin perform public.project_set_type(v_user, v_project, 'internal_rnd'); v_msg:='ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','browser role cannot call the RPC','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';

    perform set_config('request.jwt.claims', json_build_object('sub',v_owner,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    begin update public.projects set project_type='internal_rnd' where id=v_project; v_msg:='ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','even Director cannot change type bypassing audit','pass',v_msg='42501','detail',v_msg);
    begin update public.projects set description=description where id=v_project; v_msg:='ALLOWED';
    exception when others then v_msg := sqlstate||' '||sqlerrm; end;
    results := results || jsonb_build_object('check','existing project editing still works','pass',v_msg='ALLOWED','detail',v_msg);
    begin insert into public.projects(name) values ('[TEST] projekt'); v_msg:='ALLOWED';
    exception when others then v_msg := sqlstate||' '||sqlerrm; end;
    results := results || jsonb_build_object('check','existing project creation still works','pass',v_msg='ALLOWED','detail',v_msg);
    execute 'reset role';

    perform public.project_unlink_objective(v_owner, v_project, (v_obj->>'id')::uuid);
    select count(*) into v_count from public.objective_project_links where project_id=v_project;
    results := results || jsonb_build_object('check','unlink removes the link','pass',v_count=0,'detail',v_count);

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
