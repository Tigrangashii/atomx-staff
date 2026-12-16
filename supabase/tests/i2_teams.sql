-- I2 teams with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_manager uuid; v_user uuid; v_t jsonb; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
begin
  select id into v_manager from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  begin
    set local role service_role;
    begin perform public.team_save(v_user, null, '[TEST] Ekipi', null, '{}', true); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','employee cannot create a team','pass',v_msg='42501','detail',v_msg);
    v_t := public.team_save(v_manager, null, '[TEST] Ekipi', v_user, '{}', true);
    results := results || jsonb_build_object('check','HR creates a team, lead is a member','pass',
      exists(select 1 from public.team_members where team_id=(v_t->>'id')::uuid and profile_id=v_user),'detail',null);
    begin perform public.team_save(v_manager, null, '[test] ekipi', null, '{}', true); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','team name is unique','pass',v_msg='22023','detail',v_msg);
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
