-- E3 partial payments with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_e jsonb; v_r jsonb; v_id uuid; v_msg text; v_state text; v_n int;
  results jsonb := '[]'::jsonb;
  base jsonb := '{"kind":"revenue","category":"project","stage":"invoiced","amount":10000,"currency":"EUR","entry_date":"2026-11-05","description":"[TEST] Fatura me kesta"}';
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  begin
    set local role service_role;
    v_e := public.finance_save_entry(v_owner, null, 0, base, null); v_id := (v_e->>'id')::uuid;
    begin perform public.finance_add_payment(v_manager, v_id, 0, 100, current_date, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot record a payment','pass',v_msg='42501','detail',v_msg);
    v_r := public.finance_add_payment(v_owner, v_id, 0, 4000, current_date, 'kësti i parë');
    results := results || jsonb_build_object('check','part payment leaves 6000','pass',(v_r->>'left')::numeric=6000 and (select stage from public.finance_entries where id=v_id)='invoiced','detail',v_r->>'left');
    begin perform public.finance_add_payment(v_owner, v_id, 1, 6000.01, current_date, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','cannot pay more than what is left','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_add_payment(v_owner, v_id, 1, 10, current_date + 2, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','future date rejected','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_add_payment(v_owner, v_id, 0, 10, current_date, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','stale revision conflicts','pass',v_msg='PT409','detail',v_msg);
    begin perform public.finance_set_stage(v_owner, v_id, 1, 'void', null, 'gabim'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','invoice with payments cannot be voided','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_save_entry(v_owner, v_id, 1, base || '{"amount":3000}', 'ulje'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','amount cannot go below what was paid','pass',v_msg='22023','detail',v_msg);
    v_r := public.finance_add_payment(v_owner, v_id, 1, 6000, current_date, null);
    results := results || jsonb_build_object('check','last payment marks it paid','pass',(v_r->>'paidInFull')::boolean and (select stage='paid' and paid_on=current_date from public.finance_entries where id=v_id),'detail',null);
    begin perform public.finance_set_stage(v_owner, v_id, 2, 'invoiced', null, 'gabim'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','fully paid cannot be turned back without removing a payment','pass',v_msg='22023','detail',v_msg);
    begin perform public.finance_remove_payment(v_owner, (v_r->>'id')::uuid, ''); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','removing a payment needs a reason','pass',v_msg='22023','detail',v_msg);
    perform public.finance_remove_payment(v_owner, (v_r->>'id')::uuid, 'u regjistrua gabim');
    results := results || jsonb_build_object('check','removed payment returns it to invoiced','pass',(select stage='invoiced' and paid_on is null from public.finance_entries where id=v_id),'detail',null);

    reset role;
    set local role authenticated;
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    select count(*) into v_n from public.finance_payments;
    results := results || jsonb_build_object('check','employee sees no payments','pass',v_n=0,'detail',v_n);
    perform set_config('request.jwt.claims', json_build_object('sub',v_owner,'role','authenticated')::text, true);
    select count(*) into v_n from public.finance_payments where entry_id=v_id;
    results := results || jsonb_build_object('check','Director sees them','pass',v_n=1,'detail',v_n);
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
