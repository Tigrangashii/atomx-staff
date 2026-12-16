-- Phase E1 finance rules + RLS with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid;
  v_e jsonb; v_s jsonb; v_res jsonb; v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
  base jsonb := '{"kind":"cost","category":"software","stage":"planned","amount":120.50,"currency":"EUR","entry_date":"2026-11-05","description":"[TEST] Licenca"}';
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select id into v_project from public.projects where is_active order by created_at limit 1;
  begin
    set local role service_role;
    begin perform public.finance_save_entry(v_manager, null, 0, base, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot record finance','pass',v_msg='42501','detail',v_msg);
    v_e := public.finance_save_entry(v_owner, null, 0, base, null);
    results := results || jsonb_build_object('check','Director records a cost','pass',v_e->>'amount'='120.50','detail',v_e->>'amount');
    begin perform public.finance_save_entry(v_owner, null, 0, base || '{"amount":-5}', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','negative amount rejected','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_save_entry(v_owner, null, 0, base || '{"amount":1.005}', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','more than two decimals rejected','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_save_entry(v_owner, null, 0, base || '{"category":"subscription"}', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','revenue category not allowed on a cost','pass',v_msg='23514','detail',v_msg);

    begin perform public.finance_save_entry(v_owner, null, 0, base || jsonb_build_object('allocations', jsonb_build_array(
      jsonb_build_object('project_id',v_project,'percent',120))), null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','allocation over 100% rejected','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_save_entry(v_owner, null, 0, base || jsonb_build_object('project_id', v_project, 'allocations', jsonb_build_array(
      jsonb_build_object('project_id',v_project,'percent',50))), null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','a cost cannot be both on a project and split (no double count)','pass',v_msg='22023','detail',v_msg);
    v_s := public.finance_save_entry(v_owner, null, 0, base || jsonb_build_object('allocations', jsonb_build_array(
      jsonb_build_object('project_id',v_project,'percent',40))), null);
    results := results || jsonb_build_object('check','shared cost split','pass',(select percent from public.finance_allocations where entry_id=(v_s->>'id')::uuid)=40,'detail',null);

    v_res := public.finance_set_stage(v_owner, (v_e->>'id')::uuid, 0, 'invoiced', null, null);
    results := results || jsonb_build_object('check','moves forward without reason','pass',v_res->>'stage'='invoiced','detail',v_res->>'stage');
    begin perform public.finance_set_stage(v_owner, (v_e->>'id')::uuid, 1, 'paid', null, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','paid needs a payment date','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_set_stage(v_owner, (v_e->>'id')::uuid, 1, 'paid', current_date + 3, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','future payment rejected','pass',v_msg='22023','detail',v_msg);
    v_res := public.finance_set_stage(v_owner, (v_e->>'id')::uuid, 1, 'paid', current_date, null);
    results := results || jsonb_build_object('check','marked paid with date','pass',v_res->>'paid_on' is not null,'detail',v_res->>'paid_on');
    begin perform public.finance_set_stage(v_owner, (v_e->>'id')::uuid, 2, 'invoiced', null, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','going back needs a reason','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_save_entry(v_owner, (v_e->>'id')::uuid, 2, base || '{"amount":999}', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','changing a paid amount needs a reason','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_save_entry(v_owner, (v_e->>'id')::uuid, 0, base, 'x vjetër'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','stale revision conflicts','pass',v_msg='PT409','detail',v_msg);
    perform public.finance_set_stage(v_owner, (v_e->>'id')::uuid, 2, 'void', null, 'Gabim');
    begin perform public.finance_set_stage(v_owner, (v_e->>'id')::uuid, 3, 'paid', current_date, 'x2'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','void is final','pass',v_msg='22023','detail',v_msg);

    perform public.finance_save_rate(v_owner, 'CHF', '2026-01-01', 1.06);
    perform public.finance_save_rate(v_owner, 'CHF', '2026-01-01', 1.07);
    results := results || jsonb_build_object('check','rate saved once per date','pass',(select count(*)=1 and max(eur_per_unit)=1.07 from public.fx_rates where currency='CHF' and rate_date='2026-01-01'),'detail',null);
    perform public.finance_save_budget(v_owner, 2026, null, 1000, 'EUR');
    perform public.finance_save_budget(v_owner, 2026, null, 2000, 'EUR');
    results := results || jsonb_build_object('check','one company budget per year','pass',(select count(*)=1 and max(amount)=2000 from public.finance_budgets where year=2026 and project_id is null),'detail',null);
    perform public.finance_save_budget(v_owner, 2026, null, null, null);
    results := results || jsonb_build_object('check','empty budget removes it (unknown, not zero)','pass',not exists(select 1 from public.finance_budgets where year=2026 and project_id is null),'detail',null);
    perform public.finance_save_balance(v_owner, current_date, 5000, 'EUR');
    results := results || jsonb_build_object('check','bank balance saved','pass',exists(select 1 from public.finance_cash_balances where as_of=current_date),'detail',null);
    reset role;

    perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select (select count(*) from public.finance_entries)+(select count(*) from public.fx_rates)+(select count(*) from public.finance_cash_balances)+(select count(*) from public.finance_allocations) into v_count;
    results := results || jsonb_build_object('check','HR sees no financial data','pass',v_count=0,'detail',v_count);
    execute 'reset role';
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select (select count(*) from public.finance_entries)+(select count(*) from public.finance_budgets)+(select count(*) from public.finance_cash_balances) into v_count;
    results := results || jsonb_build_object('check','employee sees no financial data','pass',v_count=0,'detail',v_count);
    begin perform public.finance_save_rate(v_user,'USD',current_date,1); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','browser role cannot call finance RPCs','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    perform set_config('request.jwt.claims', json_build_object('sub',v_owner,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.finance_entries;
    results := results || jsonb_build_object('check','Director reads entries','pass',v_count=2,'detail',v_count);
    begin update public.finance_entries set amount=1; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','no direct writes, even for Director','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    begin delete from public.projects where id=v_project; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','project with financial records cannot be deleted','pass',v_msg='23503','detail',v_msg);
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
