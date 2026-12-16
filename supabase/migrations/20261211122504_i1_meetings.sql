begin;
set local lock_timeout = '5s';

-- Internal meetings shown in each person's workspace. The Director and HR
-- create them; a person sees only meetings they are part of.
create table public.meetings (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 2 and 160),
  starts_at timestamptz not null,
  duration_minutes integer not null check (duration_minutes between 5 and 480),
  place text check (char_length(place) <= 500),
  notes text check (char_length(notes) <= 2000),
  created_by uuid references public.profiles(id) on delete set null,
  cancelled_at timestamptz,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index meetings_starts_idx on public.meetings(starts_at);
create index meetings_creator_idx on public.meetings(created_by);
create table public.meeting_participants (
  meeting_id uuid not null references public.meetings(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  primary key (meeting_id, profile_id)
);
create index meeting_participants_profile_idx on public.meeting_participants(profile_id);

alter table public.meetings enable row level security;
alter table public.meeting_participants enable row level security;
revoke all on public.meetings, public.meeting_participants from anon, authenticated;
grant select on public.meetings, public.meeting_participants to authenticated;
grant all on public.meetings, public.meeting_participants to service_role;
create policy meeting_participants_read on public.meeting_participants for select to authenticated
  using (atomx_okr_private.is_active_owner()
    or (atomx_okr_private.is_active_staff() and profile_id = (select auth.uid())));
create policy meetings_read on public.meetings for select to authenticated
  using (atomx_okr_private.is_active_owner()
    or (atomx_okr_private.is_active_staff() and (created_by = (select auth.uid())
      or exists (select 1 from public.meeting_participants p
                 where p.meeting_id = id and p.profile_id = (select auth.uid())))));

create function public.meeting_save(p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.meetings; v_row public.meetings; v_when timestamptz;
        v_people uuid[]; v_added uuid[]; v_changed boolean;
begin
  v_name := atomx_projects_private.staff_manager_name(p_actor);
  if p_data->>'date' is null or p_data->>'time' is null then
    raise exception 'Vendos datën dhe orën.' using errcode = '22023';
  end if;
  v_when := ((p_data->>'date')::date + (p_data->>'time')::time) at time zone 'Europe/Budapest';
  select coalesce(array_agg(distinct x::uuid), '{}') into v_people
    from jsonb_array_elements_text(coalesce(p_data->'participants', '[]'::jsonb)) x;
  if cardinality(v_people) = 0 then
    raise exception 'Zgjidh së paku një pjesëmarrës.' using errcode = '22023';
  end if;
  if exists (select 1 from unnest(v_people) u
             where not exists (select 1 from public.profiles where id = u and is_active)) then
    raise exception 'Një pjesëmarrës nuk është aktiv.' using errcode = '22023';
  end if;

  if p_id is null then
    if v_when < now() then raise exception 'Takimi nuk mund të jetë në të kaluarën.' using errcode = '22023'; end if;
    insert into public.meetings (title, starts_at, duration_minutes, place, notes, created_by)
    values (atomx_okr_private.clean_text(p_data->>'title', 2, 160, 'Titulli'), v_when,
      coalesce((p_data->>'duration')::integer, 30),
      atomx_okr_private.clean_text(p_data->>'place', 0, 500, 'Vendi'),
      atomx_okr_private.clean_text(p_data->>'notes', 0, 2000, 'Shënimet'), p_actor)
    returning * into v_row;
    v_added := v_people;
    v_changed := false;
  else
    select * into v_old from public.meetings where id = p_id for update;
    if not found then raise exception 'Takimi nuk u gjet.' using errcode = 'P0002'; end if;
    if v_old.created_by is distinct from p_actor
       and not exists (select 1 from public.profiles where id = p_actor and role = 'owner') then
      raise exception 'Takimin e ndryshon vetëm ai që e krijoi ose Drejtori.' using errcode = '42501';
    end if;
    if v_old.cancelled_at is not null then raise exception 'Takimi është anuluar.' using errcode = '22023'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Takimi është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
    end if;
    select coalesce(array_agg(u), '{}') into v_added from unnest(v_people) u
      where not exists (select 1 from public.meeting_participants where meeting_id = p_id and profile_id = u);
    update public.meetings set
      title = atomx_okr_private.clean_text(p_data->>'title', 2, 160, 'Titulli'), starts_at = v_when,
      duration_minutes = coalesce((p_data->>'duration')::integer, 30),
      place = atomx_okr_private.clean_text(p_data->>'place', 0, 500, 'Vendi'),
      notes = atomx_okr_private.clean_text(p_data->>'notes', 0, 2000, 'Shënimet'),
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
    v_changed := v_old.starts_at <> v_when;
    delete from public.meeting_participants where meeting_id = p_id and not (profile_id = any(v_people));
  end if;
  insert into public.meeting_participants (meeting_id, profile_id)
  select v_row.id, u from unnest(v_people) u on conflict do nothing;

  insert into public.notifications (user_id, title, message)
  select u,
    case when u = any(v_added) then 'Takim i ri' else 'Takimi u shty' end,
    format('"%s" më %s.', v_row.title, to_char(v_row.starts_at at time zone 'Europe/Budapest', 'DD.MM.YYYY "në" HH24:MI'))
  from unnest(v_people) u
  where u <> p_actor and (u = any(v_added) or v_changed);

  perform atomx_okr_private.log_event('meeting', v_row.id,
    case when p_id is null then 'created' else 'updated' end, p_actor, v_name, null,
    jsonb_build_object('title', v_row.title, 'starts_at', v_row.starts_at, 'participants', to_jsonb(v_people)));
  return to_jsonb(v_row);
end $$;

create function public.meeting_cancel(p_actor uuid, p_id uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.meetings;
begin
  v_name := atomx_projects_private.staff_manager_name(p_actor);
  select * into v_row from public.meetings where id = p_id for update;
  if not found then raise exception 'Takimi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_row.created_by is distinct from p_actor
     and not exists (select 1 from public.profiles where id = p_actor and role = 'owner') then
    raise exception 'Takimin e anulon vetëm ai që e krijoi ose Drejtori.' using errcode = '42501';
  end if;
  if v_row.cancelled_at is not null then raise exception 'Takimi është anuluar tashmë.' using errcode = '22023'; end if;
  update public.meetings set cancelled_at = now(), revision = revision + 1, updated_at = now() where id = p_id;
  insert into public.notifications (user_id, title, message)
  select profile_id, 'Takimi u anulua', format('"%s" më %s nuk mbahet.', v_row.title,
    to_char(v_row.starts_at at time zone 'Europe/Budapest', 'DD.MM.YYYY "në" HH24:MI'))
  from public.meeting_participants where meeting_id = p_id and profile_id <> p_actor;
  perform atomx_okr_private.log_event('meeting', p_id, 'cancelled', p_actor, v_name, null, '{}'::jsonb);
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.meeting_save(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.meeting_cancel(uuid,uuid) from public, anon, authenticated;
grant execute on function public.meeting_save(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.meeting_cancel(uuid,uuid) to service_role;

notify pgrst, 'reload schema';
commit;
