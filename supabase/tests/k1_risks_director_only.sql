-- K1 risks: only the Director registers one; the assigned person updates only their own. Rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_r jsonb; v_id uuid; v_msg text; v_state text; v_n int;
  results jsonb := '[]'::jsonb;
  v_data jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  v_data := jsonb_build_object('category','operational','title','[TEST] Rrezik provë','probability',3,'impact',3,'owner_id',v_manager);
  begin
    set local role service_role;
    begin perform public.gov_save_risk(v_manager, null, 0, v_data); v_msg:='ALLOWED'; exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR can no longer register a risk','pass',v_msg='42501','detail',v_msg);
    begin perform public.gov_save_risk(v_user, null, 0, v_data); v_msg:='ALLOWED'; exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','an employee cannot either','pass',v_msg='42501','detail',v_msg);
    v_r := public.gov_save_risk(v_owner, null, 0, v_data); v_id := (v_r->>'id')::uuid;
    results := results || jsonb_build_object('check','the Director registers it and assigns HR','pass',v_r->>'owner_id'=v_manager::text,'detail',null);
    results := results || jsonb_build_object('check','HR is told about it','pass',
      exists(select 1 from public.notifications where user_id=v_manager and title like 'Rrezik i ri%'),'detail',null);
    v_r := public.gov_save_risk(v_manager, v_id, 0, v_data || '{"mitigation":"Masa e HR"}');
    results := results || jsonb_build_object('check','HR can update the risk assigned to them','pass',v_r->>'mitigation'='Masa e HR','detail',null);
    begin perform public.gov_save_risk(v_user, v_id, 1, v_data); v_msg:='ALLOWED'; exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','another person cannot update it','pass',v_msg='42501','detail',v_msg);
    reset role;
    set local role authenticated;
    perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
    select count(*) into v_n from public.risks;
    results := results || jsonb_build_object('check','HR sees only the risk assigned to them','pass',v_n=1,'detail',v_n);
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    select count(*) into v_n from public.risks;
    results := results || jsonb_build_object('check','an employee sees none','pass',v_n=0,'detail',v_n);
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
