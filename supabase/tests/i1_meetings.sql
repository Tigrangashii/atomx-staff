-- I1 meetings with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_manager uuid; v_user uuid; v_m jsonb; v_o jsonb; v_id uuid; v_msg text; v_state text; v_n int;
  results jsonb := '[]'::jsonb; v_data jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  v_data := jsonb_build_object('title','[TEST] Takimi javor','date',(current_date+3)::text,'time','10:00','duration',30,
    'participants', jsonb_build_array(v_user));
  begin
    set local role service_role;
    v_o := public.meeting_save(v_user, null, 0, v_data || jsonb_build_object('title','[TEST] I punonjësit','participants',jsonb_build_array(v_manager)));
    results := results || jsonb_build_object('check','employee creates a meeting','pass',(v_o->>'created_by')::uuid=v_user,'detail',null);
    perform public.meeting_cancel(v_user, (v_o->>'id')::uuid);
    results := results || jsonb_build_object('check','employee cancels own meeting','pass',
      (select cancelled_at is not null from public.meetings where id=(v_o->>'id')::uuid),'detail',null);
    v_m := public.meeting_save(v_manager, null, 0, v_data); v_id := (v_m->>'id')::uuid;
    results := results || jsonb_build_object('check','HR creates a meeting at local time','pass',
      to_char((v_m->>'starts_at')::timestamptz at time zone 'Europe/Budapest','HH24:MI')='10:00','detail',v_m->>'starts_at');
    results := results || jsonb_build_object('check','participant is notified','pass',
      exists(select 1 from public.notifications where user_id=v_user and message like '%[TEST] Takimi javor%'),'detail',null);
    begin perform public.meeting_save(v_manager, null, 0, v_data || '{"participants":[]}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','needs a participant','pass',v_msg='22023','detail',v_msg);
    begin perform public.meeting_save(v_manager, null, 0, v_data || '{"date":"2020-01-01"}'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','not in the past','pass',v_msg='22023','detail',v_msg);
    v_o := public.meeting_save(v_owner, null, 0, v_data || jsonb_build_object('title','[TEST] I drejtorit','participants',jsonb_build_array(v_owner)));
    begin perform public.meeting_cancel(v_manager, (v_o->>'id')::uuid); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','HR cannot cancel the Director''s meeting','pass',v_msg='42501','detail',v_msg);
    begin perform public.meeting_save(v_user, (v_o->>'id')::uuid, 0, v_data); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot change someone else''s meeting','pass',v_msg='42501','detail',v_msg);
    perform public.meeting_save(v_manager, v_id, 0, v_data || '{"time":"11:00"}');
    results := results || jsonb_build_object('check','moving it notifies again','pass',
      exists(select 1 from public.notifications where user_id=v_user and title='Takimi u shty' and message like '%[TEST]%'),'detail',null);
    begin perform public.meeting_save(v_manager, v_id, 0, v_data); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','stale revision conflicts','pass',v_msg='PT409','detail',v_msg);

    reset role;
    set local role authenticated;
    perform set_config('request.jwt.claims', json_build_object('sub',v_user,'role','authenticated')::text, true);
    select count(*) into v_n from public.meetings where title like '[TEST] Takimi%' or title like '[TEST] I drejtorit%';
    results := results || jsonb_build_object('check','employee sees only own meetings','pass',v_n=1,'detail',v_n);
    reset role;
    set local role service_role;
    perform public.meeting_cancel(v_manager, v_id);
    results := results || jsonb_build_object('check','creator cancels, participant told','pass',
      exists(select 1 from public.notifications where user_id=v_user and title='Takimi u anulua' and message like '%[TEST]%'),'detail',null);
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
