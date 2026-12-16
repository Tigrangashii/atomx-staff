-- C5 HR assigns tasks, with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid; v_t jsonb; v_r jsonb; base jsonb;
  v_msg text; v_state text; results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select project_id into v_project from public.project_assignments where user_id=v_user limit 1;
  base := jsonb_build_object('item_type','task','category','documentation','priority','low','title','[TEST] HR cakton','assignee_id',v_user);
  begin
    set local role service_role;
    v_t := public.work_save_item(v_manager, v_project, null, 0, base);
    results := results || jsonb_build_object('check','HR creates a task and assigns it','pass',v_t->>'assignee_id'=v_user::text,'detail',null);
    results := results || jsonb_build_object('check','the employee is notified','pass',
      exists(select 1 from public.notifications where user_id=v_user and message like '%[TEST] HR cakton'),'detail',null);
    v_r := public.work_save_item(v_manager, v_project, (v_t->>'id')::uuid, 0, base || '{"priority":"high"}');
    results := results || jsonb_build_object('check','HR edits the task','pass',v_r->>'priority'='high','detail',null);
    v_r := public.work_bulk_assign(v_manager, v_project, array[(v_t->>'id')::uuid], v_manager);
    results := results || jsonb_build_object('check','HR reassigns in bulk','pass',v_r->>'updated'='1','detail',v_r::text);
    begin perform public.work_save_item(v_user, v_project, null, 0, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee still cannot create tasks','pass',v_msg='42501','detail',v_msg);
    begin perform public.work_bulk_assign(v_user, v_project, array[(v_t->>'id')::uuid], v_user); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee still cannot assign in bulk','pass',v_msg='42501','detail',v_msg);
    begin perform public.work_set_criterion(v_manager, (v_t->>'id')::uuid, null, 'Kriter', true, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','criteria stay with the Director','pass',v_msg='42501','detail',v_msg);
    begin perform public.work_move_item(v_manager, (v_t->>'id')::uuid, 2, 'cancelled', 'provë'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','cancelling stays with the Director','pass',v_msg='42501','detail',v_msg);
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_manager,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    begin perform public.work_save_item(v_manager, v_project, null, 0, base); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','still no direct calls from the browser','pass',v_msg='42501','detail',v_msg);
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
