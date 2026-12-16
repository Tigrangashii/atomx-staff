begin;
set local lock_timeout = '5s';

-- Add a lifecycle phase between existing ones. p_after is the position to insert
-- after: 0 = first, null = at the end. Later phases move down by one.
create function public.lifecycle_insert_phase(p_actor uuid, p_project uuid, p_name text, p_after integer)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.project_phases; v_position integer; v_last integer;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  select coalesce(max(position), 0) into v_last from public.project_phases where project_id = p_project;
  if p_after is null or p_after >= v_last then
    v_position := v_last + 1;
  else
    if p_after < 0 then raise exception 'Vendi i fazës nuk është i vlefshëm.' using errcode = '22023'; end if;
    v_position := p_after + 1;
    -- Two steps, so the unique (project_id, position) rule is never broken midway.
    update public.project_phases set position = position + 100000
      where project_id = p_project and position > p_after;
    update public.project_phases set position = position - 99999
      where project_id = p_project and position > 100000;
  end if;
  insert into public.project_phases (project_id, position, name)
  values (p_project, v_position, atomx_okr_private.clean_text(p_name, 2, 160, 'Emri i fazës'))
  returning * into v_row;
  perform atomx_okr_private.log_event('project_phase', v_row.id, 'created', p_actor, v_name, null,
    jsonb_build_object('name', v_row.name, 'position', v_position));
  return to_jsonb(v_row);
end $$;
revoke all on function public.lifecycle_insert_phase(uuid,uuid,text,integer) from public, anon, authenticated;
grant execute on function public.lifecycle_insert_phase(uuid,uuid,text,integer) to service_role;

notify pgrst, 'reload schema';
commit;
