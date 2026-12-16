begin;
set local lock_timeout = '5s';

-- Phase C1: milestones, dependencies and approved roadmap baselines. Additive only.
create table public.milestones (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  phase_id uuid references public.project_phases(id) on delete set null,
  title text not null check (char_length(title) between 2 and 200),
  description text check (char_length(description) <= 2000),
  owner_id uuid references public.profiles(id) on delete set null,
  planned_date date,
  actual_date date,
  status text not null default 'planned'
    check (status in ('planned','in_progress','completed','cancelled')),
  status_note text,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index milestones_project_idx on public.milestones(project_id, planned_date);
create index milestones_phase_idx on public.milestones(phase_id);
create index milestones_owner_idx on public.milestones(owner_id);

create table public.milestone_dependencies (
  milestone_id uuid not null references public.milestones(id) on delete cascade,
  depends_on_id uuid not null references public.milestones(id) on delete cascade,
  primary key (milestone_id, depends_on_id),
  check (milestone_id <> depends_on_id)
);
create index milestone_dependencies_on_idx on public.milestone_dependencies(depends_on_id);

-- Approved snapshots are never rewritten: a change produces a new version.
create table public.roadmap_baselines (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  version integer not null,
  snapshot jsonb not null,
  reason text,
  approved_by uuid references public.profiles(id) on delete set null,
  approved_by_name text not null,
  approved_at timestamptz not null default now(),
  unique (project_id, version)
);
create index roadmap_baselines_actor_idx on public.roadmap_baselines(approved_by);

create function atomx_projects_private.guard_baseline() returns trigger
language plpgsql set search_path = pg_catalog, public as $$
begin
  if new.approved_by is null and old.approved_by is not null
     and (to_jsonb(new) - 'approved_by') = (to_jsonb(old) - 'approved_by') then
    return new;
  end if;
  raise exception 'Baseline-i i aprovuar nuk ndryshohet.' using errcode = '42501';
end $$;
revoke all on function atomx_projects_private.guard_baseline() from public, anon, authenticated;
create trigger roadmap_baselines_immutable before update on public.roadmap_baselines
  for each row execute function atomx_projects_private.guard_baseline();

alter table public.milestones enable row level security;
alter table public.milestone_dependencies enable row level security;
alter table public.roadmap_baselines enable row level security;
revoke all on public.milestones, public.milestone_dependencies, public.roadmap_baselines from anon, authenticated, service_role;
grant select on public.milestones, public.milestone_dependencies, public.roadmap_baselines to authenticated;
grant all on public.milestones, public.milestone_dependencies to service_role;
grant select, insert on public.roadmap_baselines to service_role;

create policy milestones_read on public.milestones for select to authenticated
  using (atomx_projects_private.can_read_project(project_id));
create policy milestone_dependencies_read on public.milestone_dependencies for select to authenticated
  using (exists (select 1 from public.milestones m
                 where m.id = milestone_id and atomx_projects_private.can_read_project(m.project_id)));
create policy roadmap_baselines_read on public.roadmap_baselines for select to authenticated
  using (atomx_projects_private.can_read_project(project_id));

-- Create (p_id null) or edit a milestone together with its dependencies.
create function public.roadmap_save_milestone(
  p_actor uuid, p_project uuid, p_id uuid, p_expected_revision integer, p_data jsonb, p_reason text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.milestones; v_row public.milestones; v_reason text;
        v_date date := (p_data->>'planned_date')::date;
        v_owner uuid := (p_data->>'owner_id')::uuid;
        v_phase uuid := (p_data->>'phase_id')::uuid;
        v_deps uuid[]; v_old_deps uuid[]; v_approved boolean;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  -- serialises every roadmap change of one project (cycle check, baseline)
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  select coalesce(array_agg(distinct value::uuid), '{}') into v_deps
    from jsonb_array_elements_text(coalesce(p_data->'depends_on', '[]'::jsonb));
  if p_id is not null then
    select * into v_old from public.milestones where id = p_id and project_id = p_project for update;
    if not found then raise exception 'Milestone nuk u gjet.' using errcode = 'P0002'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Milestone është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
    end if;
    if v_old.status = 'completed' and v_old.planned_date is distinct from v_date then
      raise exception 'Data e planifikuar e një milestone të përfunduar nuk ndryshohet.' using errcode = '22023';
    end if;
    select coalesce(array_agg(depends_on_id), '{}') into v_old_deps
      from public.milestone_dependencies where milestone_id = p_id;
  end if;
  if v_phase is not null and not exists (
    select 1 from public.project_phases where id = v_phase and project_id = p_project) then
    raise exception 'Faza nuk i përket këtij projekti.' using errcode = '22023';
  end if;
  if v_owner is not null and not exists (
    select 1 from public.profiles p where p.id = v_owner and p.is_active and (
      p.role in ('owner','manager')
      or exists (select 1 from public.project_assignments a
                 where a.project_id = p_project and a.user_id = p.id))) then
    raise exception 'Përgjegjësi duhet të jetë anëtar aktiv i projektit.' using errcode = '22023';
  end if;
  if (select count(*) from public.milestones
      where id = any(v_deps) and project_id = p_project and status <> 'cancelled') <> cardinality(v_deps) then
    raise exception 'Varësitë duhet të jenë milestones aktivë të të njëjtit projekt.' using errcode = '22023';
  end if;

  v_approved := exists (select 1 from public.roadmap_baselines where project_id = p_project);
  v_reason := atomx_okr_private.clean_text(p_reason, 0, 1000, 'Arsyeja');
  if v_approved and v_reason is null and (
       p_id is null
       or v_old.planned_date is distinct from v_date
       or not (v_old_deps <@ v_deps and v_deps <@ v_old_deps)) then
    raise exception 'Roadmap-i është i aprovuar: shkruaj arsyen e ndryshimit.' using errcode = '22023';
  end if;

  if p_id is null then
    insert into public.milestones (project_id, phase_id, title, description, owner_id, planned_date)
    values (p_project, v_phase,
      atomx_okr_private.clean_text(p_data->>'title', 2, 200, 'Titulli'),
      atomx_okr_private.clean_text(p_data->>'description', 0, 2000, 'Përshkrimi'),
      v_owner, v_date)
    returning * into v_row;
  else
    update public.milestones set
      phase_id = v_phase,
      title = atomx_okr_private.clean_text(p_data->>'title', 2, 200, 'Titulli'),
      description = atomx_okr_private.clean_text(p_data->>'description', 0, 2000, 'Përshkrimi'),
      owner_id = v_owner, planned_date = v_date,
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
    delete from public.milestone_dependencies where milestone_id = p_id;
  end if;

  if v_row.id = any(v_deps) or exists (
    with recursive up(id) as (
      select unnest(v_deps)
      union
      select d.depends_on_id from public.milestone_dependencies d join up on d.milestone_id = up.id
    ) select 1 from up where id = v_row.id) then
    raise exception 'Varësitë nuk mund të formojnë rreth.' using errcode = '22023';
  end if;
  insert into public.milestone_dependencies (milestone_id, depends_on_id)
  select v_row.id, unnest(v_deps);

  perform atomx_okr_private.log_event('milestone', v_row.id,
    case when p_id is null then 'created' else 'updated' end, p_actor, v_name, v_reason,
    jsonb_build_object('project_id', p_project, 'before', case when p_id is null then null else to_jsonb(v_old) end,
      'after', to_jsonb(v_row), 'depends_on', to_jsonb(v_deps)));
  return to_jsonb(v_row);
end $$;

-- Director, or the milestone owner for start/complete. Cancelling is Director-only.
create function public.roadmap_set_milestone_status(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_status text, p_note text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_actor public.profiles; v_old public.milestones; v_row public.milestones;
        v_note text; v_open integer; v_project uuid;
begin
  select * into v_actor from public.profiles where id = p_actor and is_active for share;
  if not found then raise exception 'Llogaria nuk është aktive.' using errcode = '42501'; end if;
  select project_id into v_project from public.milestones where id = p_id;
  if not found then raise exception 'Milestone nuk u gjet.' using errcode = 'P0002'; end if;
  perform 1 from public.projects where id = v_project for update;
  select * into v_old from public.milestones where id = p_id for update;
  if v_actor.role <> 'owner' and (
       v_old.owner_id is distinct from p_actor
       or p_status is null or p_status not in ('in_progress','completed')
       or v_old.status not in ('planned','in_progress')
       or (v_actor.role = 'user' and not exists (
             select 1 from public.project_assignments a
             where a.project_id = v_project and a.user_id = p_actor))) then
    raise exception 'Nuk ke leje për këtë ndryshim.' using errcode = '42501';
  end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Milestone është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if not coalesce(case v_old.status
      when 'planned' then p_status in ('in_progress','completed','cancelled')
      when 'in_progress' then p_status in ('planned','completed','cancelled')
      when 'completed' then p_status = 'in_progress'
      when 'cancelled' then p_status = 'planned'
    end, false) then
    raise exception 'Ky ndryshim statusi nuk lejohet.' using errcode = '22023';
  end if;
  v_note := atomx_okr_private.clean_text(p_note, 0, 2000, 'Shënimi');
  if v_note is null and (p_status in ('completed','cancelled') or v_old.status in ('completed','cancelled')) then
    raise exception '%', case when p_status = 'completed'
      then 'Shkruaj evidencën që milestone është arritur.'
      else 'Shkruaj arsyen e këtij ndryshimi.' end using errcode = '22023';
  end if;
  if p_status = 'completed' then
    select count(*) into v_open from public.milestone_dependencies d
      join public.milestones m on m.id = d.depends_on_id
      where d.milestone_id = p_id and m.status not in ('completed','cancelled');
    if v_open > 0 then
      raise exception 'Nuk përfundohet: % varësi ende të hapura.', v_open using errcode = '22023';
    end if;
  end if;
  update public.milestones set
    status = p_status, status_note = v_note,
    actual_date = case when p_status = 'completed' then (now() at time zone 'Europe/Budapest')::date else null end,
    revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_row;
  perform atomx_okr_private.log_event('milestone', p_id, 'status_' || p_status, p_actor,
    coalesce(nullif(btrim(v_actor.full_name), ''), 'Përdoruesi'), v_note,
    jsonb_build_object('project_id', v_project, 'from', v_old.status));
  return to_jsonb(v_row);
end $$;

create function public.roadmap_approve_baseline(p_actor uuid, p_project uuid, p_reason text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_reason text; v_version integer; v_snapshot jsonb; v_row public.roadmap_baselines;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  if not exists (select 1 from public.milestones where project_id = p_project and status <> 'cancelled') then
    raise exception 'Shto së paku një milestone para aprovimit.' using errcode = '22023';
  end if;
  if exists (select 1 from public.milestones
             where project_id = p_project and status <> 'cancelled' and planned_date is null) then
    raise exception 'Çdo milestone duhet të ketë datë para aprovimit.' using errcode = '22023';
  end if;
  select coalesce(max(version), 0) + 1 into v_version
    from public.roadmap_baselines where project_id = p_project;
  v_reason := atomx_okr_private.clean_text(p_reason, 0, 1000, 'Arsyeja');
  if v_version > 1 and v_reason is null then
    raise exception 'Shkruaj pse po aprovohet versioni i ri.' using errcode = '22023';
  end if;
  select jsonb_agg(jsonb_build_object('id', m.id, 'title', m.title, 'planned_date', m.planned_date,
      'status', m.status,
      'depends_on', (select coalesce(jsonb_agg(d.depends_on_id), '[]'::jsonb)
                     from public.milestone_dependencies d where d.milestone_id = m.id))
    order by m.planned_date, m.created_at) into v_snapshot
  from public.milestones m where m.project_id = p_project and m.status <> 'cancelled';
  insert into public.roadmap_baselines (project_id, version, snapshot, reason, approved_by, approved_by_name)
  values (p_project, v_version, v_snapshot, v_reason, p_actor, v_name) returning * into v_row;
  perform atomx_okr_private.log_event('project', p_project, 'baseline_approved', p_actor, v_name,
    v_reason, jsonb_build_object('version', v_version));
  return jsonb_build_object('id', v_row.id, 'version', v_row.version);
end $$;

revoke all on function public.roadmap_save_milestone(uuid,uuid,uuid,integer,jsonb,text) from public, anon, authenticated;
revoke all on function public.roadmap_set_milestone_status(uuid,uuid,integer,text,text) from public, anon, authenticated;
revoke all on function public.roadmap_approve_baseline(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.roadmap_save_milestone(uuid,uuid,uuid,integer,jsonb,text) to service_role;
grant execute on function public.roadmap_set_milestone_status(uuid,uuid,integer,text,text) to service_role;
grant execute on function public.roadmap_approve_baseline(uuid,uuid,text) to service_role;

notify pgrst, 'reload schema';
commit;
