begin;
set local lock_timeout = '5s';

-- HR may create, edit and assign tasks, like the Director. Cancelling, acceptance
-- criteria, repetition and templates stay with the Director.
-- Only the permission check changes, so the functions are rewritten from their
-- current definitions; grants are kept by CREATE OR REPLACE.
do $migration$
declare
  v_signature text;
  v_definition text;
  v_old constant text := 'atomx_okr_private.owner_name(p_actor)';
begin
  foreach v_signature in array array[
    'public.work_save_item(uuid,uuid,uuid,integer,jsonb)',
    'public.work_bulk_assign(uuid,uuid,uuid[],uuid)'
  ] loop
    v_definition := pg_get_functiondef(v_signature::regprocedure);
    if position(v_old in v_definition) = 0 then
      raise exception 'Permission check not found in %', v_signature;
    end if;
    execute replace(v_definition, v_old, 'atomx_projects_private.staff_manager_name(p_actor)');
  end loop;
end
$migration$;
commit;
