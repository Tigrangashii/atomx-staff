-- Phase G risk and decision rules + RLS with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_r jsonb; v_d jsonb; v_res jsonb;
  v_count int; v_n int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
  base jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  base := jsonb_build_object('category','security','title','[TEST] Rrezik','probability',2,'impact',3,'owner_id',v_user);
  begin
    set local role service_role;
    begin perform public.gov_save_risk(v_user, null, 0, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot register risks','pass',v_msg='42501','detail',v_msg);
    begin perform public.gov_save_risk(v_owner, null, 0, base - 'owner_id'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','every risk needs an owner','pass',v_msg='22023','detail',v_msg);
    begin perform public.gov_save_risk(v_owner, null, 0, base || '{"impact":9}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','impact must be 1-5','pass',v_msg='22023','detail',v_msg);
    -- Since k1 only the Director registers a risk (see k1_risks_director_only.sql).
    begin perform public.gov_save_risk(v_manager, null, 0, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot register a risk','pass',v_msg='42501','detail',v_msg);
    v_r := public.gov_save_risk(v_owner, null, 0, base);
    results := results || jsonb_build_object('check','Director registers a risk','pass',v_r->>'id' is not null,'detail',null);
    select count(*) into v_n from public.notifications where user_id=v_owner and title='Rrezik kritik';
    perform public.gov_save_risk(v_user, (v_r->>'id')::uuid, 0, base || '{"probability":5,"impact":4,"owner_id":null}');
    results := results || jsonb_build_object('check','risk owner updates it and keeps ownership','pass',
      (select owner_id=v_user and probability=5 from public.risks where id=(v_r->>'id')::uuid),'detail',null);
    results := results || jsonb_build_object('check','critical risk escalates to the Director','pass',
      (select count(*) from public.notifications where user_id=v_owner and title='Rrezik kritik')=v_n+1,'detail',null);
    perform public.gov_set_risk_status(v_user, (v_r->>'id')::uuid, 1, 'mitigating', null);
    begin perform public.gov_set_risk_status(v_user, (v_r->>'id')::uuid, 2, 'closed', 'mbaroi'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','only Director closes a risk','pass',v_msg='42501','detail',v_msg);
    begin perform public.gov_set_risk_status(v_owner, (v_r->>'id')::uuid, 2, 'closed', ' '); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','closing needs a reason','pass',v_msg='22023','detail',v_msg);

    begin perform public.gov_save_decision(v_user, null, 0, '{"title":"[TEST] V","context":"abc"}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot propose decisions','pass',v_msg='42501','detail',v_msg);
    v_d := public.gov_save_decision(v_manager, null, 0, '{"title":"[TEST] Vendim","context":"Konteksti","financial_impact":500,"currency":"EUR"}');
    results := results || jsonb_build_object('check','HR proposes a decision','pass',v_d->>'status'='proposed','detail',v_d->>'status');
    begin perform public.gov_decide(v_manager, (v_d->>'id')::uuid, 0, 'approved', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot approve','pass',v_msg='42501','detail',v_msg);
    begin perform public.gov_decide(v_owner, (v_d->>'id')::uuid, 0, 'rejected', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','rejection needs a reason','pass',v_msg='22023','detail',v_msg);
    v_res := public.gov_decide(v_owner, (v_d->>'id')::uuid, 0, 'approved', null);
    results := results || jsonb_build_object('check','Director approves','pass',v_res->>'status'='approved' and v_res->>'decided_on' is not null,'detail',null);
    begin perform public.gov_save_decision(v_owner, (v_d->>'id')::uuid, 1, '{"title":"[TEST] ndryshim","context":"abc"}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','a taken decision cannot be rewritten','pass',v_msg='22023','detail',v_msg);
    reset role;

    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.risks where title like '[TEST]%';
    results := results || jsonb_build_object('check','risk owner sees their risk','pass',v_count=1,'detail',v_count);
    select count(*) into v_count from public.management_decisions where title like '[TEST]%';
    results := results || jsonb_build_object('check','employee does not see others decisions','pass',v_count=0,'detail',v_count);
    begin update public.risks set status='closed'; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','no direct writes','pass',v_msg='42501','detail',v_msg);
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
