-- Phase B3 lifecycle rules + RLS with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_project uuid;
  v_tpl uuid; v_client uuid; v_p1 public.project_phases; v_d public.project_phase_deliverables;
  v_res jsonb; v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select id into v_project from public.projects where is_active order by created_at limit 1;
  select id into v_tpl from public.lifecycle_templates where code='product_v1';
  select id into v_client from public.lifecycle_templates where code='client_v1';
  begin
    select count(*) into v_count from public.lifecycle_template_phases where template_id=v_tpl;
    results := results || jsonb_build_object('check','product template has 12 phases','pass',v_count=12,'detail',v_count);
    select count(*) into v_count from public.lifecycle_template_phases where template_id=v_client;
    results := results || jsonb_build_object('check','client template has 15 steps','pass',v_count=15,'detail',v_count);
    perform public.project_set_type(v_owner, v_project, 'internal_saas');
    begin perform public.lifecycle_apply_template(v_manager, v_project, v_tpl); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot create phases','pass',v_msg='42501','detail',v_msg);
    begin perform public.lifecycle_apply_template(v_owner, v_project, v_client); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','template of another type rejected','pass',v_msg='22023','detail',v_msg);
    v_res := public.lifecycle_apply_template(v_owner, v_project, v_tpl);
    results := results || jsonb_build_object('check','Director applies template','pass',(v_res->>'phases')::int=12,'detail',v_res);
    begin perform public.lifecycle_apply_template(v_owner, v_project, v_tpl); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','template cannot be applied twice','pass',v_msg='PT409','detail',v_msg);

    select * into v_p1 from public.project_phases where project_id=v_project and position=1;
    perform public.lifecycle_save_phase(v_owner, v_p1.id, 0, jsonb_build_object(
      'name', v_p1.name, 'owner_id', v_user, 'planned_start','2026-12-01','planned_end','2026-12-31',
      'approved_budget', 5000, 'currency','CHF'));
    results := results || jsonb_build_object('check','Director sets owner, dates, budget','pass',
      exists(select 1 from public.project_phase_finance where phase_id=v_p1.id and approved_budget=5000 and actual_cost is null),'detail','unknown cost stays null');
    begin perform public.lifecycle_save_phase(v_owner, v_p1.id, 0, jsonb_build_object('name','stale')); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','stale revision conflicts','pass',v_msg='PT409','detail',v_msg);
    begin perform public.lifecycle_set_phase_status(v_owner, v_p1.id, 1, 'completed', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','cannot jump from not started to completed','pass',v_msg='22023','detail',v_msg);
    perform public.lifecycle_set_phase_status(v_owner, v_p1.id, 1, 'in_progress', null);
    perform public.lifecycle_set_phase_status(v_owner, (select id from public.project_phases where project_id=v_project and position=2), 0, 'in_progress', null);
    select count(*) into v_count from public.project_phases where project_id=v_project and status='in_progress';
    results := results || jsonb_build_object('check','phases may overlap','pass',v_count=2,'detail',v_count);
    begin perform public.lifecycle_set_phase_status(v_owner, v_p1.id, 2, 'completed', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlerrm; end;
    results := results || jsonb_build_object('check','cannot complete with open deliverables','pass',v_msg like 'Faza nuk mbyllet%','detail',v_msg);

    select * into v_d from public.project_phase_deliverables where phase_id=v_p1.id and position=1;
    begin perform public.lifecycle_set_deliverable(v_manager, v_d.id, 0, true, 'evidencë', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','non-owner of phase cannot mark deliverable','pass',v_msg='42501','detail',v_msg);
    begin perform public.lifecycle_set_deliverable(v_user, v_d.id, 0, true, ' ', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','evidence is required','pass',v_msg='22023','detail',v_msg);
    v_res := public.lifecycle_set_deliverable(v_user, v_d.id, 0, true, 'Dokumenti i problemit', null);
    results := results || jsonb_build_object('check','phase owner marks deliverable with evidence','pass',(v_res->>'done')::boolean,'detail',null);

    for v_d in select * from public.project_phase_deliverables where phase_id=v_p1.id and not done loop
      perform public.lifecycle_set_deliverable(v_owner, v_d.id, v_d.revision, true, 'evidencë testi', null);
    end loop;
    v_res := public.lifecycle_set_phase_status(v_owner, v_p1.id, 2, 'completed', null);
    results := results || jsonb_build_object('check','completes once all deliverables are done','pass',v_res->>'status'='completed' and v_res->>'actual_end' is not null,'detail',v_res->>'status');
    begin perform public.lifecycle_set_phase_status(v_owner, v_p1.id, 3, 'in_progress', null); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','reopening needs a reason','pass',v_msg='22023','detail',v_msg);

    begin perform public.lifecycle_decide(v_owner, v_project, 'pause', ' '); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','decision needs a reason','pass',v_msg='22023','detail',v_msg);
    perform public.lifecycle_decide(v_owner, v_project, 'pause', 'Pritet financimi');
    select count(*) into v_count from public.project_phases where project_id=v_project and status='in_progress';
    results := results || jsonb_build_object('check','pause decision pauses running phases','pass',v_count=0,'detail',v_count);

    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.project_phases where project_id=v_project;
    results := results || jsonb_build_object('check','assigned employee sees phases','pass',v_count=12,'detail',v_count);
    select count(*) into v_count from public.project_phase_finance;
    results := results || jsonb_build_object('check','employee cannot see money','pass',v_count=0,'detail',v_count);
    begin update public.project_phases set name='x2' where project_id=v_project; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot write phases directly','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.project_phase_finance;
    results := results || jsonb_build_object('check','HR cannot see money','pass',v_count=0,'detail',v_count);
    execute 'reset role';
    perform set_config('request.jwt.claims', json_build_object('sub',v_owner,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.project_phase_finance;
    results := results || jsonb_build_object('check','Director sees money','pass',v_count=1,'detail',v_count);
    execute 'reset role';

    delete from public.project_assignments where project_id=v_project and user_id=v_user;
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.project_phases where project_id=v_project;
    results := results || jsonb_build_object('check','unassigned employee sees nothing','pass',v_count=0,'detail',v_count);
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
