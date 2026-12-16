-- K2 strategy: HR reads only what is assigned to them, like an employee. Rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_total int; v_hr int; v_hr_expected int; v_dir int; v_kr_hr int; v_kr_expected int;
  v_state text; results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  select count(*) into v_total from public.objectives;
  select count(*) into v_hr_expected from public.objectives o where o.status <> 'draft'
    and (o.owner_id = v_manager or exists (select 1 from public.key_results k where k.objective_id=o.id and k.owner_id=v_manager));
  select count(*) into v_kr_expected from public.key_results k join public.objectives o on o.id=k.objective_id
    where o.status <> 'draft' and (o.owner_id = v_manager or exists (select 1 from public.key_results k2 where k2.objective_id=o.id and k2.owner_id=v_manager));
  begin
    set local role authenticated;
    perform set_config('request.jwt.claims', json_build_object('sub',v_owner,'role','authenticated')::text, true);
    select count(*) into v_dir from public.objectives;
    results := results || jsonb_build_object('check','Director still reads every objective','pass',v_dir=v_total,'detail',v_dir||' of '||v_total);
    perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
    select count(*) into v_hr from public.objectives;
    select count(*) into v_kr_hr from public.key_results;
    results := results || jsonb_build_object('check','HR reads only the objectives assigned to them','pass',v_hr=v_hr_expected,'detail',v_hr||' (expected '||v_hr_expected||')');
    results := results || jsonb_build_object('check','HR no longer reads the whole strategy','pass',v_hr < v_total or v_total = v_hr_expected,'detail',v_hr||' of '||v_total);
    results := results || jsonb_build_object('check','HR key results follow the same rule','pass',v_kr_hr=v_kr_expected,'detail',v_kr_hr||' (expected '||v_kr_expected||')');
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    results := results || jsonb_build_object('check','an employee is unchanged: only own objectives','pass',
      (select count(*) from public.objectives)=(select count(*) from public.objectives o where o.status<>'draft' and (o.owner_id=v_user or exists (select 1 from public.key_results k where k.objective_id=o.id and k.owner_id=v_user))),'detail',null);
    reset role;
    raise exception 'ROLLBACK_TEST';
  exception when others then v_state := sqlerrm;
  end;
  if v_state <> 'ROLLBACK_TEST' then results := results || jsonb_build_object('check','no unexpected error','pass',false,'detail',v_state); end if;
  perform set_config('atomx.test_results', results::text, false);
end
$test$;
select r->>'check' as "check", (r->>'pass')::boolean as pass, r->>'detail' as detail
from jsonb_array_elements(current_setting('atomx.test_results')::jsonb) r;
