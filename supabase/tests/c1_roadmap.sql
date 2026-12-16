-- Phase C1 roadmap rules + RLS with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid;
  v_a jsonb; v_b jsonb; v_res jsonb; v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select id into v_project from public.projects where is_active order by created_at limit 1;
  begin
    begin perform public.roadmap_save_milestone(v_manager, v_project, null, 0, '{"title":"x1"}', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot create milestones','pass',v_msg='42501','detail',v_msg);

    v_a := public.roadmap_save_milestone(v_owner, v_project, null, 0,
      jsonb_build_object('title','[TEST] A','owner_id',v_user), null);
    begin perform public.roadmap_approve_baseline(v_owner, v_project, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','baseline needs dates on every milestone','pass',v_msg='22023','detail',v_msg);

    v_a := public.roadmap_save_milestone(v_owner, v_project, (v_a->>'id')::uuid, 0,
      jsonb_build_object('title','[TEST] A','owner_id',v_user,'planned_date','2027-01-10'), null);
    v_b := public.roadmap_save_milestone(v_owner, v_project, null, 0,
      jsonb_build_object('title','[TEST] B','planned_date','2027-02-10','depends_on',jsonb_build_array(v_a->>'id')), null);
    select count(*) into v_count from public.milestone_dependencies where milestone_id=(v_b->>'id')::uuid;
    results := results || jsonb_build_object('check','milestone saved with dependency','pass',v_count=1,'detail',v_count);

    begin perform public.roadmap_save_milestone(v_owner, v_project, (v_a->>'id')::uuid, 1,
      jsonb_build_object('title','[TEST] A','planned_date','2027-01-10','depends_on',jsonb_build_array(v_b->>'id')), null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlerrm; end;
    results := results || jsonb_build_object('check','dependency cycle rejected','pass',v_msg like '%rreth%','detail',v_msg);

    v_res := public.roadmap_approve_baseline(v_owner, v_project, null);
    results := results || jsonb_build_object('check','Director approves baseline v1','pass',(v_res->>'version')::int=1,'detail',v_res->>'version');

    begin perform public.roadmap_save_milestone(v_owner, v_project, (v_b->>'id')::uuid, 0,
      jsonb_build_object('title','[TEST] B','planned_date','2027-03-10','depends_on',jsonb_build_array(v_a->>'id')), null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','date change after approval needs a reason','pass',v_msg='22023','detail',v_msg);
    v_b := public.roadmap_save_milestone(v_owner, v_project, (v_b->>'id')::uuid, 0,
      jsonb_build_object('title','[TEST] B','planned_date','2027-03-10','depends_on',jsonb_build_array(v_a->>'id')), 'Vonesë furnitori');
    results := results || jsonb_build_object('check','change with reason is saved and audited','pass',
      exists(select 1 from public.business_events where entity_id=(v_b->>'id')::uuid and reason='Vonesë furnitori'),'detail',null);
    select count(*) into v_count from public.roadmap_baselines b, jsonb_array_elements(b.snapshot) s
      where b.project_id=v_project and s->>'id'=v_b->>'id' and s->>'planned_date'='2027-02-10';
    results := results || jsonb_build_object('check','original approved date is preserved','pass',v_count=1,'detail',v_count);
    begin update public.roadmap_baselines set snapshot='[]' where project_id=v_project; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','baseline cannot be rewritten','pass',v_msg='42501','detail',v_msg);
    begin perform public.roadmap_approve_baseline(v_owner, v_project, null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','new baseline version needs a reason','pass',v_msg='22023','detail',v_msg);

    begin perform public.roadmap_set_milestone_status(v_owner, (v_b->>'id')::uuid, 1, 'completed', 'ev'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlerrm; end;
    results := results || jsonb_build_object('check','cannot complete before its dependency','pass',v_msg like 'Nuk përfundohet%','detail',v_msg);
    begin perform public.roadmap_set_milestone_status(v_manager, (v_a->>'id')::uuid, 1, 'in_progress', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','non-owner of milestone cannot change status','pass',v_msg='42501','detail',v_msg);
    begin perform public.roadmap_set_milestone_status(v_user, (v_a->>'id')::uuid, 1, 'cancelled', 'jo'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','milestone owner cannot cancel','pass',v_msg='42501','detail',v_msg);
    begin perform public.roadmap_set_milestone_status(v_user, (v_a->>'id')::uuid, 1, 'completed', ' '); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','completion needs evidence','pass',v_msg='22023','detail',v_msg);
    v_res := public.roadmap_set_milestone_status(v_user, (v_a->>'id')::uuid, 1, 'completed', 'Dëshmia');
    results := results || jsonb_build_object('check','milestone owner completes with evidence','pass',v_res->>'status'='completed' and v_res->>'actual_date' is not null,'detail',v_res->>'status');

    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.milestones where project_id=v_project;
    results := results || jsonb_build_object('check','assigned employee reads roadmap','pass',v_count=2,'detail',v_count);
    begin update public.milestones set planned_date='2030-01-01' where project_id=v_project; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot write directly','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    delete from public.project_assignments where project_id=v_project and user_id=v_user;
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.milestones where project_id=v_project;
    results := results || jsonb_build_object('check','unassigned employee reads nothing','pass',v_count=0,'detail',v_count);
    execute 'reset role';

    set local role service_role;
    begin delete from public.roadmap_baselines where project_id=v_project; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','server role cannot delete a baseline','pass',v_msg='42501','detail',v_msg);
    reset role;
    delete from public.projects where id=v_project;
    select count(*) into v_count from public.roadmap_baselines where project_id=v_project;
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
