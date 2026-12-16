-- C4 task templates with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid; v_t jsonb; v_tpl jsonb; v_new jsonb;
  v_count int; v_msg text; v_state text; results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select project_id into v_project from public.project_assignments where user_id=v_user limit 1;
  begin
    set local role service_role;
    v_t := public.work_save_item(v_owner, v_project, null, 0, jsonb_build_object('item_type','task','category','documentation',
      'priority','high','title','[TEST] Shabllon','description','Përshkrimi','estimated_hours',3,'assignee_id',v_user,'due_date',current_date::text));
    perform public.work_set_criterion(v_owner, (v_t->>'id')::uuid, null, 'E para', true, null);
    perform public.work_set_criterion(v_owner, (v_t->>'id')::uuid, null, 'E dyta', false, null);

    begin perform public.work_save_template(v_manager, (v_t->>'id')::uuid); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot save templates','pass',v_msg='42501','detail',v_msg);
    v_tpl := public.work_save_template(v_owner, (v_t->>'id')::uuid);
    results := results || jsonb_build_object('check','Director saves a template with criteria','pass',jsonb_array_length(v_tpl->'criteria')=2,'detail',null);
    begin perform public.work_save_template(v_owner, (v_t->>'id')::uuid); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','same name is not saved twice','pass',v_msg='PT409','detail',v_msg);
    begin perform public.work_create_from_template(v_user, v_project, (v_tpl->>'id')::uuid); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot create from a template','pass',v_msg='42501','detail',v_msg);
    v_new := public.work_create_from_template(v_owner, v_project, (v_tpl->>'id')::uuid);
    results := results || jsonb_build_object('check','new task is in backlog without assignee or date','pass',
      v_new->>'status'='backlog' and v_new->>'assignee_id' is null and v_new->>'due_date' is null and v_new->>'priority'='high','detail',null);
    results := results || jsonb_build_object('check','criteria are copied unmet, in order','pass',
      (select array_agg(title order by created_at)=array['E para','E dyta'] and not bool_or(met) from public.work_item_criteria where work_item_id=(v_new->>'id')::uuid),'detail',null);

    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.work_templates;
    results := results || jsonb_build_object('check','employee sees no templates','pass',v_count=0,'detail',v_count);
    begin delete from public.work_templates; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','no direct writes','pass',v_msg='42501','detail',v_msg);
    begin perform public.work_delete_template(v_owner, (v_tpl->>'id')::uuid); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','signed-in user cannot call functions directly','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    set local role service_role;
    perform public.work_delete_template(v_owner, (v_tpl->>'id')::uuid);
    results := results || jsonb_build_object('check','deleting a template keeps the tasks made from it','pass',
      exists(select 1 from public.work_items where id=(v_new->>'id')::uuid),'detail',null);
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
