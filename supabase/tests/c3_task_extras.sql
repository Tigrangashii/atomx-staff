-- C3 attachments, recurring tasks and bulk assignment with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid; v_t jsonb; v_t2 jsonb; v_r jsonb;
  v_file uuid := gen_random_uuid(); v_next public.work_items; v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb; base jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select project_id into v_project from public.project_assignments where user_id=v_user limit 1;
  base := jsonb_build_object('item_type','task','category','documentation','priority','low','title','[TEST] C3',
    'assignee_id',v_user,'due_date',(current_date - 3)::text,'estimated_hours',2);
  begin
    set local role service_role;
    v_t := public.work_save_item(v_owner, v_project, null, 0, base);
    v_t2 := public.work_save_item(v_owner, v_project, null, 0, base - 'assignee_id' - 'due_date');

    begin perform public.work_set_repeat(v_user, (v_t->>'id')::uuid, 0, 'week'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','only Director sets repetition','pass',v_msg='42501','detail',v_msg);
    begin perform public.work_set_repeat(v_owner, (v_t2->>'id')::uuid, 0, 'week'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','repetition needs a due date','pass',v_msg='22023','detail',v_msg);
    perform public.work_set_criterion(v_owner, (v_t->>'id')::uuid, null, 'Kriter', false, null);
    v_r := public.work_set_repeat(v_owner, (v_t->>'id')::uuid, 0, 'week');
    results := results || jsonb_build_object('check','repetition saved','pass',v_r->>'repeat_every'='week','detail',null);

    perform public.work_move_item(v_owner, (v_t->>'id')::uuid, 1, 'in_progress', null);
    perform public.work_move_item(v_owner, (v_t->>'id')::uuid, 2, 'review', null);
    perform public.work_move_item(v_owner, (v_t->>'id')::uuid, 3, 'done', 'u krye');
    select * into v_next from public.work_items where title='[TEST] C3' and repeat_every='week';
    results := results || jsonb_build_object('check','completing creates the next task in backlog','pass',
      v_next.id is not null and v_next.status='backlog' and v_next.assignee_id=v_user,'detail',v_next.status);
    results := results || jsonb_build_object('check','next due date is in the future, on the same weekday','pass',
      v_next.due_date > current_date and (v_next.due_date - (current_date - 3)) % 7 = 0,'detail',v_next.due_date);
    results := results || jsonb_build_object('check','criteria are copied unmet','pass',
      (select count(*)=1 and not bool_or(met) from public.work_item_criteria where work_item_id=v_next.id),'detail',null);
    perform public.work_move_item(v_owner, (v_t->>'id')::uuid, 4, 'review', 'rihapje');
    perform public.work_move_item(v_owner, (v_t->>'id')::uuid, 5, 'done', 'u krye sërish');
    select count(*) into v_count from public.work_items where title='[TEST] C3' and due_date > current_date;
    results := results || jsonb_build_object('check','reopening and finishing again does not duplicate','pass',v_count=1,'detail',v_count);

    begin perform public.work_bulk_assign(v_user, v_project, array[v_next.id], v_user); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','only Director assigns in bulk','pass',v_msg='42501','detail',v_msg);
    begin perform public.work_bulk_assign(v_owner, v_project, array[v_next.id, (v_t->>'id')::uuid], v_manager); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','closed task refuses the whole batch','pass',v_msg='PT409' and
      (select assignee_id=v_user from public.work_items where id=v_next.id),'detail',v_msg);
    v_r := public.work_bulk_assign(v_owner, v_project, array[v_next.id, (v_t2->>'id')::uuid], v_manager);
    results := results || jsonb_build_object('check','two tasks reassigned','pass',(v_r->>'updated')::int=2,'detail',v_r::text);

    perform public.work_add_attachment(v_user, (v_t2->>'id')::uuid, v_file, 'oferta.pdf', 'test/'||v_file, 'application/pdf', 100);
    results := results || jsonb_build_object('check','project member attaches a file','pass',true,'detail',null);
    begin perform public.work_add_attachment(v_user, (v_t2->>'id')::uuid, gen_random_uuid(), 'x.pdf', 'test/big', 'application/pdf', 5000000); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','file over 4 MB refused','pass',v_msg='23514','detail',v_msg);
    perform public.work_add_attachment(v_owner, (v_t2->>'id')::uuid, gen_random_uuid(), 'b.pdf', 'test/b', 'application/pdf', 100);
    begin perform public.work_remove_attachment(v_user, (v_t2->>'id')::uuid,
      (select id from public.work_item_attachments where storage_path='test/b')); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','cannot delete someone else''s file','pass',v_msg='42501','detail',v_msg);

    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.work_item_attachments where work_item_id=(v_t2->>'id')::uuid;
    results := results || jsonb_build_object('check','member sees the files','pass',v_count=2,'detail',v_count);
    begin delete from public.work_item_attachments; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','no direct writes','pass',v_msg='42501','detail',v_msg);
    begin perform public.work_bulk_assign(v_owner, v_project, array[v_next.id], v_user); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','signed-in user cannot call functions directly','pass',v_msg='42501','detail',v_msg);
    select count(*) into v_count from storage.objects where bucket_id='work-attachments';
    results := results || jsonb_build_object('check','bucket is not readable directly','pass',v_count=0,'detail',v_count);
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
