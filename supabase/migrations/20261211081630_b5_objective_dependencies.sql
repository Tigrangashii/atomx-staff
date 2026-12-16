begin;
set local lock_timeout = '5s';

-- What an objective depends on, in words (same shape as phase dependencies). Additive only.
alter table public.objectives
  add column dependencies text check (char_length(dependencies) <= 1000);

create function public.okr_set_dependencies(p_actor uuid, p_id uuid, p_expected_revision integer, p_text text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.objectives; v_row public.objectives;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_old from public.objectives where id = p_id for update;
  if not found then raise exception 'Objektivi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Objektivi është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  update public.objectives
  set dependencies = atomx_okr_private.clean_text(p_text, 0, 1000, 'Varësitë'),
      revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_row;
  perform atomx_okr_private.log_event('objective', p_id, 'dependencies_changed', p_actor, v_name, null,
    jsonb_build_object('from', v_old.dependencies, 'to', v_row.dependencies));
  return to_jsonb(v_row);
end $$;
revoke all on function public.okr_set_dependencies(uuid,uuid,integer,text) from public, anon, authenticated;
grant execute on function public.okr_set_dependencies(uuid,uuid,integer,text) to service_role;

notify pgrst, 'reload schema';
commit;
