-- Phase F sales rules + RLS with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid;
  v_market jsonb; v_plan jsonb; v_lead jsonb; v_res jsonb; v_cust uuid; v_sub jsonb;
  v_count int; v_msg text; v_state text; v_n int;
  results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select id into v_project from public.projects where is_active order by created_at limit 1;
  begin
    set local role service_role;
    begin perform public.crm_save_market(v_manager, '[TEST] Treg'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','only Director creates markets','pass',v_msg='42501','detail',v_msg);
    v_market := public.crm_save_market(v_owner, '[TEST] Treg');
    v_plan := public.crm_save_plan(v_owner, jsonb_build_object('name','[TEST] Pro','project_id',v_project,'price_monthly',29,'currency','EUR'));
    results := results || jsonb_build_object('check','Director creates market and plan','pass',v_plan->>'id' is not null,'detail',v_plan->>'price_monthly');
    select count(*) into v_n from public.notifications where user_id=v_manager;
    v_lead := public.crm_save_lead(v_owner, null, 0, jsonb_build_object('name','[TEST] Firma','owner_id',v_manager,'market_id',v_market->>'id'));
    results := results || jsonb_build_object('check','lead created and assignee notified','pass',
      (select count(*) from public.notifications where user_id=v_manager)=v_n+1,'detail',v_lead->>'stage');
    begin perform public.crm_save_lead(v_manager, null, 0, '{"name":"[TEST] x2"}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','assignee cannot create leads','pass',v_msg='42501','detail',v_msg);
    v_res := public.crm_save_lead(v_manager, (v_lead->>'id')::uuid, 0, jsonb_build_object('name','[TEST] Firma','owner_id',v_user,'next_step','Telefono'));
    results := results || jsonb_build_object('check','assignee edits own lead but cannot reassign it','pass',
      v_res->>'owner_id'=v_manager::text and v_res->>'next_step'='Telefono','detail',null);
    begin perform public.crm_set_lead_stage(v_user, (v_lead->>'id')::uuid, 1, 'contacted', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','another employee cannot move the lead','pass',v_msg='42501','detail',v_msg);
    perform public.crm_set_lead_stage(v_manager, (v_lead->>'id')::uuid, 1, 'contacted', null);
    begin perform public.crm_set_lead_stage(v_manager, (v_lead->>'id')::uuid, 2, 'lost', ' '); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','losing needs a reason','pass',v_msg='22023','detail',v_msg);
    perform public.crm_set_lead_stage(v_manager, (v_lead->>'id')::uuid, 2, 'won', null);
    select id into v_cust from public.crm_customers where lead_id=(v_lead->>'id')::uuid;
    results := results || jsonb_build_object('check','winning creates the customer','pass',v_cust is not null,'detail',null);
    begin perform public.crm_set_lead_stage(v_owner, (v_lead->>'id')::uuid, 3, 'lost', 'x2x'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','a won lead is final','pass',v_msg='22023','detail',v_msg);
    begin perform public.crm_start_subscription(v_manager, v_cust, (v_plan->>'id')::uuid, current_date); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','only Director manages subscriptions','pass',v_msg='42501','detail',v_msg);
    v_sub := public.crm_start_subscription(v_owner, v_cust, (v_plan->>'id')::uuid, current_date - 10);
    results := results || jsonb_build_object('check','subscription keeps the agreed price','pass',v_sub->>'price_monthly'='29.00','detail',v_sub->>'price_monthly');
    begin perform public.crm_start_subscription(v_owner, v_cust, (v_plan->>'id')::uuid, current_date); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','no two active subscriptions for one product','pass',v_msg='PT409','detail',v_msg);
    begin perform public.crm_end_subscription(v_owner, (v_sub->>'id')::uuid, current_date, ''); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','leaving needs a reason','pass',v_msg='22023','detail',v_msg);
    v_res := public.crm_end_subscription(v_owner, (v_sub->>'id')::uuid, current_date, 'Çmimi');
    results := results || jsonb_build_object('check','subscription ends with reason','pass',v_res->>'ended_on' is not null,'detail',null);
    perform public.crm_save_lead(v_owner, null, 0, '{"name":"[TEST] Pa pronar"}');
    reset role;

    perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.crm_leads where name like '[TEST]%';
    results := results || jsonb_build_object('check','assignee sees only own leads','pass',v_count=1,'detail',v_count);
    select (select count(*) from public.crm_customers)+(select count(*) from public.crm_subscriptions)+(select count(*) from public.crm_plans)+(select count(*) from public.crm_campaigns) into v_count;
    results := results || jsonb_build_object('check','assignee sees no customers, prices or campaigns','pass',v_count=0,'detail',v_count);
    begin update public.crm_leads set stage='won'; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','no direct writes','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.crm_leads where name like '[TEST]%';
    results := results || jsonb_build_object('check','employee without leads sees none','pass',v_count=0,'detail',v_count);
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
