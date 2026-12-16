-- Phase H AI request log RLS with the real DEV identities. Everything is rolled back.
do $test$
declare
  v_owner uuid; v_user uuid; v_count int; v_msg text; v_state text;
  results jsonb := '[]'::jsonb;
begin
  select id into v_owner from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into v_user from public.profiles where role='user' and is_active order by created_at limit 1;
  begin
    set local role service_role;
    insert into public.ai_requests(actor_id, question) values (v_owner, '[TEST] pyetje AI');
    results := results || jsonb_build_object('check','server records a question','pass',true,'detail',null);
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_owner,'role','authenticated')::text, true);
    perform set_config('role','authenticated', true);
    select count(*) into v_count from public.ai_requests where question='[TEST] pyetje AI';
    results := results || jsonb_build_object('check','Director reads the log','pass',v_count=1,'detail',v_count);
    begin delete from public.ai_requests; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','Director cannot delete the log','pass',v_msg='42501','detail',v_msg);
    perform set_config('request.jwt.claims', jsonb_build_object('sub',v_user,'role','authenticated')::text, true);
    select count(*) into v_count from public.ai_requests;
    results := results || jsonb_build_object('check','employee sees nothing','pass',v_count=0,'detail',v_count);
    begin insert into public.ai_requests(actor_id, question) values (v_user, '[TEST] direct'); v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','no direct writes','pass',v_msg='42501','detail',v_msg);
    execute 'reset role';
    set local role anon;
    begin select count(*) into v_count from public.ai_requests; v_msg:='ALLOWED';
    exception when others then v_msg:=sqlstate; end;
    results := results || jsonb_build_object('check','anonymous has no access','pass',v_msg='42501','detail',v_msg);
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
