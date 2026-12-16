begin;
set local lock_timeout = '5s';

-- Only the Director registers a new risk. A person assigned to a risk can still
-- update that one, and nobody else's. (Before, HR could also register risks.)
create or replace function public.gov_save_risk(p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_actor public.profiles; v_old public.risks; v_row public.risks; v_name text;
        v_owner uuid := (p_data->>'owner_id')::uuid;
        v_p int := (p_data->>'probability')::int; v_i int := (p_data->>'impact')::int;
begin
  select * into v_actor from public.profiles where id = p_actor and is_active for share;
  if not found then raise exception 'Llogaria nuk është aktive.' using errcode = '42501'; end if;
  v_name := coalesce(nullif(btrim(v_actor.full_name), ''), 'Përdoruesi');
  if p_id is not null then
    select * into v_old from public.risks where id = p_id for update;
    if not found then raise exception 'Rreziku nuk u gjet.' using errcode = 'P0002'; end if;
    if v_actor.role <> 'owner' then
      if v_old.owner_id is distinct from p_actor then
        raise exception 'Vetëm Drejtori ose përgjegjësi i rrezikut.' using errcode = '42501';
      end if;
      v_owner := v_old.owner_id;
    end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Rreziku është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
    end if;
  elsif v_actor.role <> 'owner' then
    raise exception 'Rrezikun e regjistron vetëm Drejtori.' using errcode = '42501';
  end if;
  if v_p is null or v_p not between 1 and 5 or v_i is null or v_i not between 1 and 5 then
    raise exception 'Gjasa dhe ndikimi janë nga 1 deri 5.' using errcode = '22023';
  end if;
  if v_owner is null or not exists (select 1 from public.profiles where id = v_owner and is_active) then
    raise exception 'Çdo rrezik duhet të ketë përgjegjës.' using errcode = '22023';
  end if;
  if p_id is null then
    insert into public.risks (category, title, description, project_id, owner_id, probability, impact, mitigation, review_on)
    values (p_data->>'category', atomx_okr_private.clean_text(p_data->>'title', 3, 200, 'Titulli'),
      atomx_okr_private.clean_text(p_data->>'description', 0, 4000, 'Përshkrimi'),
      (p_data->>'project_id')::uuid, v_owner, v_p, v_i,
      atomx_okr_private.clean_text(p_data->>'mitigation', 0, 4000, 'Masat'), (p_data->>'review_on')::date)
    returning * into v_row;
  else
    update public.risks set category = p_data->>'category',
      title = atomx_okr_private.clean_text(p_data->>'title', 3, 200, 'Titulli'),
      description = atomx_okr_private.clean_text(p_data->>'description', 0, 4000, 'Përshkrimi'),
      project_id = (p_data->>'project_id')::uuid, owner_id = v_owner, probability = v_p, impact = v_i,
      mitigation = atomx_okr_private.clean_text(p_data->>'mitigation', 0, 4000, 'Masat'),
      review_on = (p_data->>'review_on')::date, revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
  end if;
  if v_owner <> p_actor and v_owner is distinct from v_old.owner_id then
    insert into public.notifications (user_id, title, message)
    values (v_owner, 'Rrezik i ri nën përgjegjësinë tënde', v_row.title);
  end if;
  -- Escalation: a severity of 15 or more reaches the Director.
  if v_p * v_i >= 15 and coalesce(v_old.probability * v_old.impact, 0) < 15 then
    insert into public.notifications (user_id, title, message)
    select id, 'Rrezik kritik', format('%s (ashpërsia %s nga 25)', v_row.title, v_p * v_i)
    from public.profiles where role = 'owner' and is_active and id <> p_actor;
  end if;
  perform atomx_okr_private.log_event('risk', v_row.id, case when p_id is null then 'created' else 'updated' end,
    p_actor, v_name, null, jsonb_build_object('probability', v_p, 'impact', v_i));
  return to_jsonb(v_row);
end $$;

notify pgrst, 'reload schema';
commit;
