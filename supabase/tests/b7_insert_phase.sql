-- B7 insert a phase between others, with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_user uuid; v_project uuid; v_third uuid; v_fourth uuid; v_count int; v_r jsonb;
  v_msg text; v_state text; results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select project_id into v_project from public.project_phases group by project_id having count(*) >= 5 limit 1;
  select count(*) into v_count from public.project_phases where project_id=v_project;
  select id into v_third from public.project_phases where project_id=v_project order by position offset 2 limit 1;
  select id into v_fourth from public.project_phases where project_id=v_project order by position offset 3 limit 1;
  begin
    set local role service_role;
    begin perform public.lifecycle_insert_phase(v_user, v_project, '[TEST] x', 3); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot add phases','pass',v_msg='42501','detail',v_msg);
    v_r := public.lifecycle_insert_phase(v_owner, v_project, '[TEST] Mes 3 dhe 4', 3);
    results := results || jsonb_build_object('check','new phase takes position 4','pass',v_r->>'position'='4','detail',v_r->>'position');
    results := results || jsonb_build_object('check','third stays, old fourth becomes fifth','pass',
      (select position from public.project_phases where id=v_third)=3 and (select position from public.project_phases where id=v_fourth)=5,'detail',null);
    results := results || jsonb_build_object('check','positions stay 1..n without holes','pass',
      (select count(*)=v_count+1 and max(position)=v_count+1 and count(distinct position)=v_count+1 from public.project_phases where project_id=v_project),'detail',null);
    v_r := public.lifecycle_insert_phase(v_owner, v_project, '[TEST] E para', 0);
    results := results || jsonb_build_object('check','can be placed first','pass',v_r->>'position'='1','detail',null);
    v_r := public.lifecycle_insert_phase(v_owner, v_project, '[TEST] Ne fund', null);
    results := results || jsonb_build_object('check','or at the end','pass',(v_r->>'position')::int=v_count+3,'detail',v_r->>'position');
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
