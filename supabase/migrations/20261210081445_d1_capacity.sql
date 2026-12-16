begin;
set local lock_timeout = '5s';

-- Phase D1: working schedules, skills and project allocations. Additive only.
-- Departments, leave and official holidays already exist and are reused.
create table public.work_schedules (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  weekly_hours numeric(5,2) not null check (weekly_hours > 0 and weekly_hours <= 80),
  work_days smallint[] not null
    check (cardinality(work_days) between 1 and 7 and work_days <@ array[1,2,3,4,5,6,7]::smallint[]),
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);
create index work_schedules_updated_by_idx on public.work_schedules(updated_by);

create table public.skills (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  created_at timestamptz not null default now()
);
create unique index skills_name_unique on public.skills (lower(name));

create table public.profile_skills (
  profile_id uuid not null references public.profiles(id) on delete cascade,
  skill_id uuid not null references public.skills(id) on delete cascade,
  level smallint not null check (level between 1 and 5),
  primary key (profile_id, skill_id)
);
create index profile_skills_skill_idx on public.profile_skills(skill_id);

create table public.allocations (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  project_id uuid not null references public.projects(id) on delete cascade,
  percent smallint not null check (percent between 1 and 100),
  starts_on date not null,
  ends_on date not null,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  check (ends_on >= starts_on)
);
create index allocations_profile_idx on public.allocations(profile_id, starts_on);
create index allocations_project_idx on public.allocations(project_id);
create index allocations_creator_idx on public.allocations(created_by);

-- A person sees their own rows; HR and the Director see everyone's.
create function atomx_projects_private.can_read_person(p_profile uuid) returns boolean
language sql stable security definer set search_path = pg_catalog, public as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.is_active
      and (p.id = p_profile or p.role in ('owner','manager')))
$$;
revoke all on function atomx_projects_private.can_read_person(uuid) from public, anon;
grant execute on function atomx_projects_private.can_read_person(uuid) to authenticated, service_role;

alter table public.work_schedules enable row level security;
alter table public.skills enable row level security;
alter table public.profile_skills enable row level security;
alter table public.allocations enable row level security;
revoke all on public.work_schedules, public.skills, public.profile_skills, public.allocations from anon, authenticated;
grant select on public.work_schedules, public.skills, public.profile_skills, public.allocations to authenticated;
grant all on public.work_schedules, public.skills, public.profile_skills, public.allocations to service_role;

create policy work_schedules_read on public.work_schedules for select to authenticated
  using (atomx_projects_private.can_read_person(profile_id));
create policy skills_read on public.skills for select to authenticated
  using (atomx_okr_private.is_active_staff());
create policy profile_skills_read on public.profile_skills for select to authenticated
  using (atomx_projects_private.can_read_person(profile_id));
create policy allocations_read on public.allocations for select to authenticated
  using (atomx_projects_private.can_read_person(profile_id));

create function atomx_projects_private.staff_manager_name(p_actor uuid) returns text
language plpgsql set search_path = pg_catalog, public as $$
declare v text;
begin
  select coalesce(nullif(btrim(full_name), ''), 'HR') into v from public.profiles
  where id = p_actor and is_active and role in ('owner','manager') for share;
  if not found then
    raise exception 'Vetëm Drejtori ose HR mund ta bëjë këtë veprim.' using errcode = '42501';
  end if;
  return v;
end $$;
revoke all on function atomx_projects_private.staff_manager_name(uuid) from public, anon, authenticated;
grant execute on function atomx_projects_private.staff_manager_name(uuid) to service_role;

-- Department (nullable), weekly schedule (null hours = unknown) in one save.
create function public.capacity_save_person(
  p_actor uuid, p_profile uuid, p_department uuid, p_weekly_hours numeric, p_work_days smallint[]
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_days smallint[];
begin
  v_name := atomx_projects_private.staff_manager_name(p_actor);
  perform 1 from public.profiles where id = p_profile and is_active for update;
  if not found then raise exception 'Punonjësi nuk u gjet.' using errcode = 'P0002'; end if;
  if p_department is not null and not exists (select 1 from public.departments where id = p_department) then
    raise exception 'Departamenti nuk u gjet.' using errcode = 'P0002';
  end if;
  update public.profiles set department_id = p_department
    where id = p_profile and department_id is distinct from p_department;
  if p_weekly_hours is null then
    delete from public.work_schedules where profile_id = p_profile;
  else
    select coalesce(array_agg(distinct d order by d), '{}') into v_days from unnest(p_work_days) d;
    if p_weekly_hours <= 0 or p_weekly_hours > 80 then
      raise exception 'Orët javore duhet të jenë 1 deri 80.' using errcode = '22023';
    end if;
    if cardinality(v_days) = 0 or not (v_days <@ array[1,2,3,4,5,6,7]::smallint[]) then
      raise exception 'Zgjidh ditët e punës.' using errcode = '22023';
    end if;
    insert into public.work_schedules (profile_id, weekly_hours, work_days, updated_by)
    values (p_profile, p_weekly_hours, v_days, p_actor)
    on conflict (profile_id) do update set weekly_hours = excluded.weekly_hours,
      work_days = excluded.work_days, updated_by = p_actor, updated_at = now();
  end if;
  perform atomx_okr_private.log_event('profile', p_profile, 'capacity_updated', p_actor, v_name, null,
    jsonb_build_object('department', p_department, 'weekly_hours', p_weekly_hours));
  return jsonb_build_object('ok', true);
end $$;

create function public.capacity_save_department(p_actor uuid, p_name text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_dep text; v_row public.departments;
begin
  v_name := atomx_projects_private.staff_manager_name(p_actor);
  v_dep := atomx_okr_private.clean_text(p_name, 2, 80, 'Emri i departamentit');
  if exists (select 1 from public.departments where lower(name) = lower(v_dep)) then
    raise exception 'Ky departament ekziston.' using errcode = 'PT409';
  end if;
  insert into public.departments (name) values (v_dep) returning * into v_row;
  perform atomx_okr_private.log_event('department', v_row.id, 'created', p_actor, v_name, null,
    jsonb_build_object('name', v_dep));
  return to_jsonb(v_row);
end $$;

-- p_level null removes the skill from the person.
create function public.capacity_set_skill(p_actor uuid, p_profile uuid, p_skill text, p_level smallint)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_skill text; v_id uuid;
begin
  v_name := atomx_projects_private.staff_manager_name(p_actor);
  perform 1 from public.profiles where id = p_profile and is_active for share;
  if not found then raise exception 'Punonjësi nuk u gjet.' using errcode = 'P0002'; end if;
  v_skill := atomx_okr_private.clean_text(p_skill, 2, 80, 'Aftësia');
  select id into v_id from public.skills where lower(name) = lower(v_skill);
  if p_level is null then
    delete from public.profile_skills where profile_id = p_profile and skill_id = v_id;
  else
    if p_level < 1 or p_level > 5 then raise exception 'Niveli është 1 deri 5.' using errcode = '22023'; end if;
    if v_id is null then insert into public.skills (name) values (v_skill) returning id into v_id; end if;
    insert into public.profile_skills (profile_id, skill_id, level) values (p_profile, v_id, p_level)
    on conflict (profile_id, skill_id) do update set level = excluded.level;
  end if;
  perform atomx_okr_private.log_event('profile', p_profile, 'skill_updated', p_actor, v_name, null,
    jsonb_build_object('skill', v_skill, 'level', p_level));
  return jsonb_build_object('ok', true);
end $$;

create function public.capacity_add_allocation(
  p_actor uuid, p_profile uuid, p_project uuid, p_percent smallint, p_from date, p_to date
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.allocations;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.projects where id = p_project for share;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  if not atomx_projects_private.is_member(p_project, p_profile) then
    raise exception 'Personi duhet të jetë anëtar i projektit (cakto te faqja e projektit).' using errcode = '22023';
  end if;
  if p_percent is null or p_percent < 1 or p_percent > 100 then
    raise exception 'Përqindja është 1 deri 100.' using errcode = '22023';
  end if;
  if p_from is null or p_to is null or p_to < p_from then
    raise exception 'Kontrollo datat e alokimit.' using errcode = '22023';
  end if;
  if exists (select 1 from public.allocations where profile_id = p_profile and project_id = p_project
             and starts_on <= p_to and ends_on >= p_from) then
    raise exception 'Ky person ka tashmë alokim në këtë projekt për këto data.' using errcode = 'PT409';
  end if;
  insert into public.allocations (profile_id, project_id, percent, starts_on, ends_on, created_by)
  values (p_profile, p_project, p_percent, p_from, p_to, p_actor) returning * into v_row;
  perform atomx_okr_private.log_event('profile', p_profile, 'allocation_added', p_actor, v_name, null,
    to_jsonb(v_row));
  return to_jsonb(v_row);
end $$;

create function public.capacity_remove_allocation(p_actor uuid, p_id uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.allocations;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  delete from public.allocations where id = p_id returning * into v_row;
  if not found then raise exception 'Alokimi nuk u gjet.' using errcode = 'P0002'; end if;
  perform atomx_okr_private.log_event('profile', v_row.profile_id, 'allocation_removed', p_actor, v_name,
    null, to_jsonb(v_row));
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.capacity_save_person(uuid,uuid,uuid,numeric,smallint[]) from public, anon, authenticated;
revoke all on function public.capacity_save_department(uuid,text) from public, anon, authenticated;
revoke all on function public.capacity_set_skill(uuid,uuid,text,smallint) from public, anon, authenticated;
revoke all on function public.capacity_add_allocation(uuid,uuid,uuid,smallint,date,date) from public, anon, authenticated;
revoke all on function public.capacity_remove_allocation(uuid,uuid) from public, anon, authenticated;
grant execute on function public.capacity_save_person(uuid,uuid,uuid,numeric,smallint[]) to service_role;
grant execute on function public.capacity_save_department(uuid,text) to service_role;
grant execute on function public.capacity_set_skill(uuid,uuid,text,smallint) to service_role;
grant execute on function public.capacity_add_allocation(uuid,uuid,uuid,smallint,date,date) to service_role;
grant execute on function public.capacity_remove_allocation(uuid,uuid) to service_role;

notify pgrst, 'reload schema';
commit;
