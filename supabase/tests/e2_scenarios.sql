-- Phase E2 scenario permissions with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid;
  v_s jsonb; v_res jsonb; v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
  base jsonb := '{"name":"[TEST] Skenari","currency":"EUR","horizon":24,"assumptions":{"price":10},"variants":{}}';
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  begin
    set local role service_role;
    begin perform public.finance_save_scenario(v_manager, null, 0, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot save scenarios','pass',v_msg='42501','detail',v_msg);
    v_s := public.finance_save_scenario(v_owner, null, 0, base);
    results := results || jsonb_build_object('check','Director saves a scenario','pass',v_s->>'id' is not null,'detail',v_s->>'horizon');
    begin perform public.finance_save_scenario(v_owner, null, 0, base || '{"horizon":18}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','only 12/24/36/60 month horizons','pass',v_msg='23514','detail',v_msg);
    begin perform public.finance_save_scenario(v_owner, null, 0, base || '{"assumptions":"x"}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','assumptions must be an object','pass',v_msg='22023','detail',v_msg);
    v_res := public.finance_save_scenario(v_owner, (v_s->>'id')::uuid, 0, base || '{"horizon":36}');
    results := results || jsonb_build_object('check','Director updates it','pass',v_res->>'horizon'='36','detail',v_res->>'revision');
    begin perform public.finance_save_scenario(v_owner, (v_s->>'id')::uuid, 0, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','stale revision conflicts','pass',v_msg='PT409','detail',v_msg);
    reset role;
    perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.finance_scenarios;
    results := results || jsonb_build_object('check','HR sees no scenarios','pass',v_count=0,'detail',v_count);
    execute 'reset role';
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.finance_scenarios;
    results := results || jsonb_build_object('check','employee sees no scenarios','pass',v_count=0,'detail',v_count);
    begin perform public.finance_archive_scenario(v_user, (v_s->>'id')::uuid); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','browser role cannot call the RPC','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    set local role service_role;
    perform public.finance_archive_scenario(v_owner, (v_s->>'id')::uuid);
    begin perform public.finance_save_scenario(v_owner, (v_s->>'id')::uuid, 2, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','archived scenario cannot be edited','pass',v_msg='P0002','detail',v_msg);
    reset role;
    results := results || jsonb_build_object('check','history is kept','pass',
      (select count(*) from public.business_events where entity_id=(v_s->>'id')::uuid)=3,'detail',null);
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
