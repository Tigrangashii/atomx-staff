begin;
set local lock_timeout = '5s';

-- Every active person may create a meeting. Changing or cancelling it stays
-- with its creator or the Director.
create function atomx_projects_private.staff_name(p_actor uuid) returns text
language plpgsql security invoker set search_path = pg_catalog, public as $$
declare v text;
begin
  select coalesce(nullif(btrim(full_name), ''), 'Stafi') into v
  from public.profiles where id = p_actor and is_active for share;
  if not found then
    raise exception 'Llogaria nuk është aktive.' using errcode = '42501';
  end if;
  return v;
end $$;
revoke all on function atomx_projects_private.staff_name(uuid) from public, anon, authenticated;
grant execute on function atomx_projects_private.staff_name(uuid) to service_role;

-- Only the "who may do this" check of the two meeting functions changes.
do $migration$
declare f regprocedure; def text;
begin
  foreach f in array array[
    'public.meeting_save(uuid,uuid,integer,jsonb)'::regprocedure,
    'public.meeting_cancel(uuid,uuid)'::regprocedure]
  loop
    def := pg_get_functiondef(f);
    if position('atomx_projects_private.staff_manager_name(' in def) = 0 then
      raise exception 'Unexpected definition of %', f;
    end if;
    execute replace(def, 'atomx_projects_private.staff_manager_name(', 'atomx_projects_private.staff_name(');
  end loop;
end $migration$;

notify pgrst, 'reload schema';
commit;
