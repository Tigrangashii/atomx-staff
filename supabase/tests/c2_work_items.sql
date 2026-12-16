-- Phase C2 task rules + RLS with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid;
  v_epic jsonb; v_t jsonb; v_sub jsonb; v_dep jsonb; v_c jsonb; v_res jsonb;
  v_count int; v_n int; v_msg text; v_state text; v_id uuid; v_rev int; s text;
  results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select id into v_project from public.projects where is_active order by created_at limit 1;
  begin
    begin perform public.work_save_item(v_manager, v_project, null, 0, '{"title":"xx","item_type":"task","category":"design"}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot create tasks','pass',v_msg='42501','detail',v_msg);

    v_epic := public.work_save_item(v_owner, v_project, null, 0, '{"title":"[TEST] Epic","item_type":"epic","category":"design"}');
    select count(*) into v_n from public.notifications where user_id=v_user;
    v_t := public.work_save_item(v_owner, v_project, null, 0, jsonb_build_object('title','[TEST] Detyra','item_type','task',
      'category','design','parent_id',v_epic->>'id','assignee_id',v_user,'reviewer_id',v_manager));
    results := results || jsonb_build_object('check','task under epic with assignee and reviewer','pass',v_t->>'status'='backlog','detail',v_t->>'number');
    results := results || jsonb_build_object('check','assignee is notified','pass',(select count(*) from public.notifications where user_id=v_user)=v_n+1,'detail',null);
    v_id := (v_t->>'id')::uuid;

    begin perform public.work_save_item(v_owner, v_project, null, 0, jsonb_build_object('title','[TEST] sub','item_type','subtask','category','design','parent_id',v_epic->>'id')); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','subtask needs a task as parent','pass',v_msg='22023','detail',v_msg);
    begin perform public.work_save_item(v_owner, v_project, null, 0, jsonb_build_object('title','[TEST] same','item_type','task','category','design','assignee_id',v_user,'reviewer_id',v_user)); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','nobody reviews their own task','pass',v_msg='22023','detail',v_msg);

    v_sub := public.work_save_item(v_owner, v_project, null, 0, jsonb_build_object('title','[TEST] Nëndetyra','item_type','subtask','category','design','parent_id',v_id));
    v_dep := public.work_save_item(v_owner, v_project, null, 0, jsonb_build_object('title','[TEST] Varësia','item_type','task','category','design'));
    v_t := public.work_save_item(v_owner, v_project, v_id, 0, jsonb_build_object('title','[TEST] Detyra','item_type','task',
      'category','design','parent_id',v_epic->>'id','assignee_id',v_user,'reviewer_id',v_manager,'depends_on',jsonb_build_array(v_dep->>'id')));
    begin perform public.work_save_item(v_owner, v_project, (v_dep->>'id')::uuid, 0, jsonb_build_object('title','[TEST] Varësia','item_type','task','category','design','depends_on',jsonb_build_array(v_id))); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlerrm; end;
    results := results || jsonb_build_object('check','dependency cycle rejected','pass',v_msg like '%rreth%','detail',v_msg);
    v_c := public.work_set_criterion(v_owner, v_id, null, '[TEST] Dizajni i aprovuar', true, false);

    begin perform public.work_move_item(v_user, v_id, 1, 'in_progress', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','cannot skip workflow steps','pass',v_msg='22023','detail',v_msg);
    perform public.work_move_item(v_user, v_id, 1, 'ready', null);
    perform public.work_move_item(v_user, v_id, 2, 'in_progress', null);
    results := results || jsonb_build_object('check','assignee moves step by step','pass',(select status from public.work_items where id=v_id)='in_progress','detail',null);

    perform public.work_update_progress(v_user, v_id, 3, jsonb_build_object('blocked_reason','Pritet klienti','blocker_owner_id',v_owner,'actual_hours',3));
    begin perform public.work_move_item(v_user, v_id, 4, 'review', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','blocked task cannot advance','pass',v_msg='22023','detail',v_msg);
    perform public.work_update_progress(v_user, v_id, 4, jsonb_build_object('actual_hours',3));
    select count(*) into v_n from public.notifications where user_id=v_manager;
    perform public.work_move_item(v_user, v_id, 5, 'review', null);
    results := results || jsonb_build_object('check','reviewer is notified','pass',(select count(*) from public.notifications where user_id=v_manager)=v_n+1,'detail',null);
    begin perform public.work_move_item(v_user, v_id, 6, 'done', 'gati'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','assignee cannot approve own work','pass',v_msg='42501','detail',v_msg);
    begin perform public.work_move_item(v_manager, v_id, 6, 'done', 'ok'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlerrm; end;
    results := results || jsonb_build_object('check','not done while mandatory criterion unmet','pass',v_msg like '%kritere%','detail',v_msg);
    perform public.work_set_criterion(v_user, v_id, (v_c->>'id')::uuid, null, null, true);
    begin perform public.work_move_item(v_manager, v_id, 6, 'done', 'ok'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlerrm; end;
    results := results || jsonb_build_object('check','not done while dependency open','pass',v_msg like '%varësi%','detail',v_msg);
    update public.work_items set status='cancelled' where id=(v_dep->>'id')::uuid;
    begin perform public.work_move_item(v_manager, v_id, 6, 'done', 'ok'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlerrm; end;
    results := results || jsonb_build_object('check','not done while subtask open','pass',v_msg like '%nënpunë%','detail',v_msg);
    perform public.work_move_item(v_owner, (v_sub->>'id')::uuid, 0, 'cancelled', 'e panevojshme');
    begin perform public.work_move_item(v_manager, v_id, 6, 'done', ' '); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','done needs evidence','pass',v_msg='22023','detail',v_msg);
    v_res := public.work_move_item(v_manager, v_id, 6, 'done', 'U kontrollua dizajni');
    results := results || jsonb_build_object('check','reviewer completes with evidence','pass',v_res->>'status'='done' and v_res->>'completed_at' is not null,'detail',v_res->>'status');
    begin perform public.work_move_item(v_manager, v_id, 7, 'review', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','reopen needs a reason','pass',v_msg='22023','detail',v_msg);

    perform public.work_add_comment(v_user, v_id, 'Faleminderit');
    results := results || jsonb_build_object('check','member can comment','pass',(select count(*) from public.work_item_comments where work_item_id=v_id)=1,'detail',null);

    -- engineering workflow has nine steps
    v_res := public.work_save_item(v_owner, v_project, null, 0, '{"title":"[TEST] Bug","item_type":"task","category":"bug"}');
    v_rev := 0;
    foreach s in array array['ready','in_progress','code_review','qa','approval','ready_for_release','deployed','done'] loop
      perform public.work_move_item(v_owner, (v_res->>'id')::uuid, v_rev, s, 'testuar');
      v_rev := v_rev + 1;
    end loop;
    results := results || jsonb_build_object('check','engineering workflow runs end to end','pass',(select status from public.work_items where id=(v_res->>'id')::uuid)='done','detail',v_rev);

    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.work_items where project_id=v_project;
    results := results || jsonb_build_object('check','assigned employee reads project tasks','pass',v_count=5,'detail',v_count);
    begin update public.work_items set status='done' where id=v_id; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot write directly','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    delete from public.project_assignments where project_id=v_project and user_id=v_user;
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.work_items where project_id=v_project;
    results := results || jsonb_build_object('check','unassigned employee reads nothing','pass',v_count=0,'detail',v_count);
    execute 'reset role';
    begin perform public.work_add_comment(v_user, v_id, 'jo anëtar'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','removed member cannot comment','pass',v_msg='42501','detail',v_msg);

    -- the server role must be able to run the whole path
    set local role service_role;
    begin
      v_res := public.work_save_item(v_owner, v_project, null, 0, '{"title":"[TEST] svc","item_type":"task","category":"design"}');
      perform public.work_move_item(v_owner, (v_res->>'id')::uuid, 0, 'ready', null);
      perform public.work_add_comment(v_owner, (v_res->>'id')::uuid, 'ok');
      v_msg := 'ALLOWED';
    exception when others then v_msg:=sqlstate||' '||sqlerrm; end;
    results := results || jsonb_build_object('check','server role can run the RPCs','pass',v_msg='ALLOWED','detail',v_msg);
    reset role;
    delete from public.projects where id=v_project;
    select count(*) into v_count from public.work_items where project_id=v_project;
    results := results || jsonb_build_object('check','deleting a project still works (cascade)','pass',v_count=0,'detail',v_count);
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
