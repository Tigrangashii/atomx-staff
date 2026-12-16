-- F2 customer care + B5 objective dependencies with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_customer uuid; v_obj public.objectives; v_item uuid; v_r jsonb;
  v_count int; v_msg text; v_state text; results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_customer from public.crm_customers limit 1;
  select * into v_obj from public.objectives order by created_at limit 1;
  begin
    set local role service_role;
    delete from public.crm_customer_items where customer_id = v_customer;
    begin perform public.crm_add_customer_item(v_manager, v_customer, 'support', 'x y', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot add customer records','pass',v_msg='42501','detail',v_msg);
    v_r := public.crm_add_customer_item(v_owner, v_customer, 'onboarding', null, null);
    results := results || jsonb_build_object('check','standard onboarding steps are added','pass',v_r->>'added'='4','detail',v_r::text);
    begin perform public.crm_add_customer_item(v_owner, v_customer, 'onboarding', null, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','they are not added twice','pass',v_msg='PT409','detail',v_msg);
    perform public.crm_add_customer_item(v_owner, v_customer, 'support', '[TEST] Nuk hapet raporti', null);
    select id into v_item from public.crm_customer_items where title='[TEST] Nuk hapet raporti';
    begin perform public.crm_set_customer_item(v_owner, v_item, true, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','closing support needs the solution','pass',v_msg='22023','detail',v_msg);
    v_r := public.crm_set_customer_item(v_owner, v_item, true, 'U rregullua');
    results := results || jsonb_build_object('check','support request closed','pass',(v_r->>'done')::boolean,'detail',null);
    perform public.crm_add_customer_item(v_owner, v_customer, 'feedback', '[TEST] Shumë mirë', 5::smallint);
    begin perform public.crm_add_customer_item(v_owner, v_customer, 'feedback', '[TEST] gabim', 9::smallint); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','rating is 1 to 5','pass',v_msg='22023','detail',v_msg);

    v_r := public.okr_set_dependencies(v_owner, v_obj.id, v_obj.revision, '[TEST] Pagesat të jenë gati');
    results := results || jsonb_build_object('check','Director saves objective dependencies','pass',v_r->>'dependencies' like '[TEST]%','detail',null);
    begin perform public.okr_set_dependencies(v_owner, v_obj.id, v_obj.revision, 'x'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','stale objective edit is rejected','pass',v_msg='PT409','detail',v_msg);
    begin perform public.okr_set_dependencies(v_manager, v_obj.id, v_obj.revision+1, 'x'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot change dependencies','pass',v_msg='42501','detail',v_msg);

    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_manager,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.crm_customer_items;
    results := results || jsonb_build_object('check','HR sees no customer records','pass',v_count=0,'detail',v_count);
    begin delete from public.crm_customer_items; v_msg:='ALLOWED';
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
