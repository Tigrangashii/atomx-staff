-- Phase B1 OKR: RPC rules + RLS against the real DEV identities.
-- Everything runs inside one sub-block that is always rolled back, so no
-- period, objective, measurement, event or notification survives the test.
-- Run on DEV only; the final SELECT lists every check with pass=true/false.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid;
  v_period uuid; v_obj jsonb; v_obj2 jsonb; v_kr jsonb; v_m jsonb; v_tmp jsonb;
  v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;

  begin
    -- HR cannot plan strategy
    begin
      perform public.okr_save_period(v_manager, null, 'annual', '[TEST] 2031', '2031-01-01', '2031-12-31', null);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot create a period','pass',v_msg='42501','detail',v_msg);

    v_period := (public.okr_save_period(v_owner, null, 'annual', '[TEST] 2031', '2031-01-01', '2031-12-31', null)->>'id')::uuid;
    results := results || jsonb_build_object('check','Director creates a period','pass',v_period is not null,'detail',v_period);

    begin
      perform public.okr_save_period(v_owner, null, 'month', '[TEST] bad', '2031-01-01', '2031-03-31', v_period);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','month longer than 31 days rejected','pass',v_msg='22023','detail',v_msg);

    v_obj := public.okr_save_objective(v_owner, null, 0, jsonb_build_object(
      'period_id', v_period, 'level', 'company', 'owner_id', v_user, 'title', '[TEST] Objektiv kompanie'));
    results := results || jsonb_build_object('check','Director creates draft objective','pass',v_obj->>'status'='draft','detail',v_obj->>'status');

    begin
      perform public.okr_set_objective_status(v_owner, (v_obj->>'id')::uuid, 0, 'active', null);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlerrm; end;
    results := results || jsonb_build_object('check','approval requires a key result','pass',v_msg like 'Shto të paktën%','detail',v_msg);

    begin
      perform public.okr_save_key_result(v_owner, null, 0, jsonb_build_object(
        'objective_id', v_obj->>'id', 'owner_id', v_user, 'title', '[TEST] KR', 'metric_kind', 'number',
        'direction', 'increase', 'baseline', 100, 'target', 50), null);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','increase with target below baseline rejected','pass',v_msg='22023','detail',v_msg);

    v_kr := public.okr_save_key_result(v_owner, null, 0, jsonb_build_object(
      'objective_id', v_obj->>'id', 'owner_id', v_user, 'title', '[TEST] Klientë që paguajnë',
      'metric_kind', 'number', 'unit', 'klientë', 'direction', 'increase', 'baseline', 0, 'target', 100), null);
    results := results || jsonb_build_object('check','Director adds key result','pass',v_kr->>'id' is not null,'detail',v_kr->>'direction');

    begin
      perform public.okr_submit_measurement(v_user, (v_kr->>'id')::uuid, 10, current_date, 'para aprovimit', null);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','no measurement before approval','pass',v_msg='22023','detail',v_msg);

    v_obj := public.okr_set_objective_status(v_owner, (v_obj->>'id')::uuid, 0, 'active', null);
    results := results || jsonb_build_object('check','Director approves objective','pass',v_obj->>'status'='active' and v_obj->>'approved_by'=v_owner::text,'detail',v_obj->>'status');

    begin
      perform public.okr_save_objective(v_owner, (v_obj->>'id')::uuid, 0, jsonb_build_object(
        'period_id', v_period, 'level', 'company', 'owner_id', v_user, 'title', '[TEST] stale'));
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','stale objective revision returns conflict','pass',v_msg='PT409','detail',v_msg);

    begin
      perform public.okr_save_key_result(v_owner, (v_kr->>'id')::uuid, 0, jsonb_build_object(
        'owner_id', v_user, 'title', '[TEST] Klientë që paguajnë', 'metric_kind', 'number',
        'direction', 'increase', 'baseline', 0, 'target', 120), null);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','approved target change needs a reason','pass',v_msg='22023','detail',v_msg);

    begin
      perform public.okr_submit_measurement(v_manager, (v_kr->>'id')::uuid, 30, current_date, 'nuk jam pronar', null);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','non-owner HR cannot submit measurement','pass',v_msg='42501','detail',v_msg);

    begin
      perform public.okr_submit_measurement(v_user, (v_kr->>'id')::uuid, 30, current_date + 5, 'e ardhmja', null);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','future measurement date rejected','pass',v_msg='22023','detail',v_msg);

    select count(*) into v_count from public.notifications where user_id = v_owner;
    v_m := public.okr_submit_measurement(v_user, (v_kr->>'id')::uuid, 25, current_date, 'Raporti i faturimit', 'https://example.org/r');
    results := results || jsonb_build_object('check','KR owner submits measurement','pass',v_m->>'status'='submitted','detail',v_m->>'status');
    results := results || jsonb_build_object('check','Director notified of measurement',
      'pass',(select count(*) from public.notifications where user_id = v_owner) = v_count + 1,'detail',null);

    begin
      perform public.okr_review_measurement(v_user, (v_m->>'id')::uuid, 0, 'verify', null);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot verify own measurement','pass',v_msg='42501','detail',v_msg);

    begin
      perform public.okr_review_measurement(v_owner, (v_m->>'id')::uuid, 0, 'reject', '  ');
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','rejection requires a reason','pass',v_msg='22023','detail',v_msg);

    v_tmp := public.okr_review_measurement(v_owner, (v_m->>'id')::uuid, 0, 'verify', null);
    results := results || jsonb_build_object('check','Director verifies measurement','pass',v_tmp->>'status'='verified','detail',v_tmp->>'status');
    results := results || jsonb_build_object('check','employee notified of verification',
      'pass',exists(select 1 from public.notifications where user_id=v_user and title='Matja u verifikua'),'detail',null);

    begin
      perform public.okr_review_measurement(v_owner, (v_m->>'id')::uuid, 1, 'reject', 'dyfish');
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','double review returns conflict','pass',v_msg='PT409','detail',v_msg);

    begin
      perform public.okr_save_key_result(v_owner, (v_kr->>'id')::uuid, 0, jsonb_build_object(
        'owner_id', v_user, 'title', '[TEST] Klientë që paguajnë', 'metric_kind', 'number',
        'direction', 'increase', 'baseline', 10, 'target', 100), 'ndryshim baze');
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','baseline locked after verified measurement','pass',v_msg='22023','detail',v_msg);

    v_tmp := public.okr_save_key_result(v_owner, (v_kr->>'id')::uuid, 0, jsonb_build_object(
      'owner_id', v_user, 'title', '[TEST] Klientë që paguajnë', 'metric_kind', 'number',
      'direction', 'increase', 'baseline', 0, 'target', 120), 'Synim i rishikuar nga bordi');
    results := results || jsonb_build_object('check','target change with reason is audited',
      'pass',exists(select 1 from public.business_events where entity_id=(v_kr->>'id')::uuid and reason='Synim i rishikuar nga bordi'),'detail',v_tmp->>'target');

    -- A second draft owned by HR must stay invisible to the employee.
    v_obj2 := public.okr_save_objective(v_owner, null, 0, jsonb_build_object(
      'period_id', v_period, 'level', 'individual', 'owner_id', v_manager, 'title', '[TEST] Draft i HR',
      'parent_id', v_obj->>'id'));
    begin
      perform public.okr_save_objective(v_owner, (v_obj->>'id')::uuid, (v_obj->>'revision')::int, jsonb_build_object(
        'period_id', v_period, 'level', 'company', 'owner_id', v_user, 'title', '[TEST] Objektiv kompanie',
        'parent_id', v_obj2->>'id'));
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','objective hierarchy cycle rejected','pass',v_msg='22023','detail',v_msg);

    begin
      update public.business_events set reason='x' where entity_id=(v_obj->>'id')::uuid;
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','audit trail is append-only','pass',v_msg='42501','detail',v_msg);

    ---------------------------------------------------------------- RLS as employee
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.objectives where period_id = v_period;
    results := results || jsonb_build_object('check','employee sees own approved objective only (not HR draft)','pass',v_count=1,'detail',v_count);
    select count(*) into v_count from public.key_result_measurements where key_result_id=(v_kr->>'id')::uuid;
    results := results || jsonb_build_object('check','employee sees measurements of own KR','pass',v_count=1,'detail',v_count);
    select count(*) into v_count from public.business_events;
    results := results || jsonb_build_object('check','employee cannot read audit trail','pass',v_count=0,'detail',v_count);
    begin
      insert into public.objectives(period_id, level, title) values (v_period, 'company', '[TEST] direct');
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot write objectives directly','pass',v_msg='42501','detail',v_msg);
    begin
      perform public.okr_submit_measurement(v_user, (v_kr->>'id')::uuid, 1, current_date, 'direkt', null);
      v_msg := 'ALLOWED';
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','browser role cannot call OKR RPCs','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';

    ---------------------------------------------------------------- RLS as HR
    perform set_config('request.jwt.claims', json_build_object('sub',v_manager,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.objectives where period_id = v_period;
    results := results || jsonb_build_object('check','HR reads the whole strategy','pass',v_count=2,'detail',v_count);
    select count(*) into v_count from public.business_events;
    results := results || jsonb_build_object('check','HR cannot read audit trail','pass',v_count=0,'detail',v_count);
    execute 'reset role';

    ---------------------------------------------------------------- RLS as Director / anon
    perform set_config('request.jwt.claims', json_build_object('sub',v_owner,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.business_events where entity_id=(v_obj->>'id')::uuid;
    results := results || jsonb_build_object('check','Director reads audit trail (created + approved; refused attempts leave no event)','pass',v_count=2,'detail',v_count);
    execute 'reset role';

    perform set_config('request.jwt.claims', json_build_object('role','anon')::text, true);
    perform set_config('role','anon', true);
    begin
      select count(*) into v_count from public.objectives;
      v_msg := 'ROWS:' || v_count;
    exception when others then v_msg := sqlstate; end;
    results := results || jsonb_build_object('check','anon reads no objectives','pass',v_msg in ('ROWS:0','42501'),'detail',v_msg);
    execute 'reset role';

    raise exception 'ROLLBACK_TEST';
  exception when others then
    v_state := sqlerrm;
  end;
  if v_state <> 'ROLLBACK_TEST' then
    results := results || jsonb_build_object('check','test completed without unexpected error','pass',false,'detail',v_state);
  end if;
  perform set_config('atomx.test_results', results::text, false);
end
$test$;

select r->>'check' as "check", (r->>'pass')::boolean as pass, r->>'detail' as detail
from jsonb_array_elements(current_setting('atomx.test_results')::jsonb) r;
