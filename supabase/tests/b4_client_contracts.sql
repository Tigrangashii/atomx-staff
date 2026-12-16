-- B4 client contracts and change requests with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid; v_c jsonb; v_ch jsonb; v_r jsonb;
  v_count int; v_msg text; v_state text; results jsonb := '[]'::jsonb; base jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  base := '{"client_name":"[TEST] Klienti","contract_value":10000,"currency":"EUR"}';
  begin
    insert into public.projects(name) values ('[TEST] kontrata') returning id into v_project;
    set local role service_role;
    begin perform public.contract_save(v_manager, v_project, 0, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot save a contract','pass',v_msg='42501','detail',v_msg);
    begin perform public.contract_add_change(v_owner, v_project, '{"title":"x y"}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','change needs a contract first','pass',v_msg='22023','detail',v_msg);
    begin perform public.contract_save(v_owner, v_project, 0, base || '{"contract_value":0}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','value must be positive','pass',v_msg='22023','detail',v_msg);
    v_c := public.contract_save(v_owner, v_project, 0, base);
    results := results || jsonb_build_object('check','Director saves the contract','pass',v_c->>'revision'='0','detail',null);
    v_c := public.contract_save(v_owner, v_project, 0, base || '{"contract_value":12000}');
    results := results || jsonb_build_object('check','edit bumps the revision','pass',v_c->>'revision'='1','detail',v_c->>'revision');
    begin perform public.contract_save(v_owner, v_project, 0, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','stale edit is rejected','pass',v_msg='PT409','detail',v_msg);

    v_ch := public.contract_add_change(v_owner, v_project, '{"title":"[TEST] Modul shtesë","amount":900,"extra_hours":12}');
    begin perform public.contract_save(v_owner, v_project, 1, base || '{"currency":"CHF"}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','currency is locked once changes exist','pass',v_msg='22023','detail',v_msg);
    begin perform public.contract_decide_change(v_owner, v_project, (v_ch->>'id')::uuid, 0, 'approved', null, current_date, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','approval needs the client approver','pass',v_msg='22023','detail',v_msg);
    begin perform public.contract_decide_change(v_owner, v_project, (v_ch->>'id')::uuid, 0, 'approved', 'Anna', current_date + 3, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','approval date cannot be in the future','pass',v_msg='22023','detail',v_msg);
    begin perform public.contract_decide_change(v_owner, v_project, (v_ch->>'id')::uuid, 0, 'rejected', null, null, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','rejection needs a reason','pass',v_msg='22023','detail',v_msg);
    v_r := public.contract_decide_change(v_owner, v_project, (v_ch->>'id')::uuid, 0, 'approved', 'Anna', current_date, null);
    results := results || jsonb_build_object('check','change approved with who and when','pass',v_r->>'status'='approved' and v_r->>'client_approver'='Anna','detail',null);
    begin perform public.contract_decide_change(v_owner, v_project, (v_ch->>'id')::uuid, 1, 'rejected', null, null, 'jo'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','a decision is final','pass',v_msg='PT409','detail',v_msg);

    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_owner,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.project_contracts where project_id=v_project;
    results := results || jsonb_build_object('check','Director reads the contract','pass',v_count=1,'detail',v_count);
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_manager,'role','authenticated')::text, true);
    select (select count(*) from public.project_contracts) + (select count(*) from public.project_change_requests) into v_count;
    results := results || jsonb_build_object('check','HR sees no contract data','pass',v_count=0,'detail',v_count);
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_user,'role','authenticated')::text, true);
    select (select count(*) from public.project_contracts) + (select count(*) from public.project_change_requests) into v_count;
    results := results || jsonb_build_object('check','employee sees no contract data','pass',v_count=0,'detail',v_count);
    begin update public.project_contracts set contract_value = 1; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','no direct writes','pass',v_msg='42501','detail',v_msg);
    begin perform public.contract_save(v_owner, v_project, 1, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','signed-in user cannot call functions directly','pass',v_msg='42501','detail',v_msg);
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
