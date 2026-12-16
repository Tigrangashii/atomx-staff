begin;
set local lock_timeout = '5s';

-- Teams: named groups of people with one lead. Managed by the Director and HR.
create table public.teams (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 120),
  lead_id uuid references public.profiles(id) on delete set null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index teams_name_idx on public.teams(lower(name)) where is_active;
create index teams_lead_idx on public.teams(lead_id);
create table public.team_members (
  team_id uuid not null references public.teams(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  primary key (team_id, profile_id)
);
create index team_members_profile_idx on public.team_members(profile_id);

-- Performance reviews are written by a person. The stored facts only inform
-- them; nothing is scored automatically.
create table public.performance_reviews (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.profiles(id) on delete cascade,
  reviewer_id uuid references public.profiles(id) on delete set null,
  period_start date not null,
  period_end date not null,
  overall text check (overall in ('needs_support','meets','exceeds')),
  strengths text check (char_length(strengths) <= 4000),
  improvements text check (char_length(improvements) <= 4000),
  next_goals text check (char_length(next_goals) <= 4000),
  facts jsonb not null default '{}'::jsonb,
  status text not null default 'draft' check (status in ('draft','shared','acknowledged')),
  employee_comment text check (char_length(employee_comment) <= 4000),
  shared_at timestamptz,
  acknowledged_at timestamptz,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (period_end >= period_start)
);
create index performance_reviews_employee_idx on public.performance_reviews(employee_id);
create index performance_reviews_reviewer_idx on public.performance_reviews(reviewer_id);

alter table public.teams enable row level security;
alter table public.team_members enable row level security;
alter table public.performance_reviews enable row level security;
revoke all on public.teams, public.team_members, public.performance_reviews from anon, authenticated;
grant select on public.teams, public.team_members, public.performance_reviews to authenticated;
grant all on public.teams, public.team_members, public.performance_reviews to service_role;
create policy teams_read on public.teams for select to authenticated
  using (atomx_okr_private.is_active_staff());
create policy team_members_read on public.team_members for select to authenticated
  using (atomx_okr_private.is_active_staff());
-- The Director sees all; others what they wrote, or what was shared with them.
create policy performance_reviews_read on public.performance_reviews for select to authenticated
  using (atomx_okr_private.is_active_owner()
    or (atomx_okr_private.is_active_staff() and (reviewer_id = (select auth.uid())
      or (employee_id = (select auth.uid()) and status <> 'draft'))));

create function public.team_save(p_actor uuid, p_id uuid, p_name text, p_lead uuid, p_members uuid[], p_active boolean)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.teams; v_people uuid[]; v_title text;
begin
  v_name := atomx_projects_private.staff_manager_name(p_actor);
  v_title := atomx_okr_private.clean_text(p_name, 2, 120, 'Emri i ekipit');
  -- The lead is always a member of the team.
  select coalesce(array_agg(distinct u), '{}') into v_people
    from unnest(coalesce(p_members, '{}') || case when p_lead is null then '{}'::uuid[] else array[p_lead] end) u;
  if exists (select 1 from unnest(v_people) u
             where not exists (select 1 from public.profiles where id = u and is_active)) then
    raise exception 'Një anëtar nuk është aktiv.' using errcode = '22023';
  end if;
  if exists (select 1 from public.teams where lower(name) = lower(v_title) and is_active and id is distinct from p_id) then
    raise exception 'Ekziston një ekip me këtë emër.' using errcode = '22023';
  end if;
  if p_id is null then
    insert into public.teams (name, lead_id) values (v_title, p_lead) returning * into v_row;
  else
    update public.teams set name = v_title, lead_id = p_lead, is_active = coalesce(p_active, true), updated_at = now()
    where id = p_id returning * into v_row;
    if not found then raise exception 'Ekipi nuk u gjet.' using errcode = 'P0002'; end if;
    delete from public.team_members where team_id = p_id and not (profile_id = any(v_people));
  end if;
  insert into public.team_members (team_id, profile_id)
  select v_row.id, u from unnest(v_people) u on conflict do nothing;
  perform atomx_okr_private.log_event('team', v_row.id,
    case when p_id is null then 'created' else 'updated' end, p_actor, v_name, null,
    jsonb_build_object('name', v_row.name, 'lead', p_lead, 'members', to_jsonb(v_people), 'active', v_row.is_active));
  return to_jsonb(v_row);
end $$;

-- The Director may review anyone else; HR only employees.
create function public.review_save(p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_role text; v_old public.performance_reviews; v_row public.performance_reviews;
        v_employee uuid := (p_data->>'employee_id')::uuid; v_target text;
        v_from date := (p_data->>'period_start')::date; v_to date := (p_data->>'period_end')::date;
begin
  v_name := atomx_projects_private.staff_manager_name(p_actor);
  select role into v_role from public.profiles where id = p_actor;
  if p_id is not null then
    select * into v_old from public.performance_reviews where id = p_id for update;
    if not found then raise exception 'Vlerësimi nuk u gjet.' using errcode = 'P0002'; end if;
    if v_old.reviewer_id is distinct from p_actor and v_role <> 'owner' then
      raise exception 'Vlerësimin e ndryshon vetëm autori ose Drejtori.' using errcode = '42501';
    end if;
    if v_old.status <> 'draft' then
      raise exception 'Vlerësimi i dërguar nuk ndryshohet.' using errcode = '22023';
    end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Vlerësimi është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
    end if;
    v_employee := v_old.employee_id;
  end if;
  select role into v_target from public.profiles where id = v_employee;
  if v_target is null then raise exception 'Punonjësi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_employee = p_actor then
    raise exception 'Nuk mund ta vlerësosh veten.' using errcode = '42501';
  end if;
  if v_role <> 'owner' and v_target <> 'user' then
    raise exception 'HR vlerëson vetëm punonjësit.' using errcode = '42501';
  end if;
  if v_from is null or v_to is null or v_to < v_from then
    raise exception 'Vendos periudhën e vlerësimit.' using errcode = '22023';
  end if;
  if p_id is null then
    insert into public.performance_reviews (employee_id, reviewer_id, period_start, period_end, overall,
      strengths, improvements, next_goals, facts)
    values (v_employee, p_actor, v_from, v_to, p_data->>'overall',
      atomx_okr_private.clean_text(p_data->>'strengths', 0, 4000, 'Pikat e forta'),
      atomx_okr_private.clean_text(p_data->>'improvements', 0, 4000, 'Çka të përmirësohet'),
      atomx_okr_private.clean_text(p_data->>'next_goals', 0, 4000, 'Synimet'),
      coalesce(p_data->'facts', '{}'::jsonb))
    returning * into v_row;
  else
    update public.performance_reviews set period_start = v_from, period_end = v_to, overall = p_data->>'overall',
      strengths = atomx_okr_private.clean_text(p_data->>'strengths', 0, 4000, 'Pikat e forta'),
      improvements = atomx_okr_private.clean_text(p_data->>'improvements', 0, 4000, 'Çka të përmirësohet'),
      next_goals = atomx_okr_private.clean_text(p_data->>'next_goals', 0, 4000, 'Synimet'),
      facts = coalesce(p_data->'facts', '{}'::jsonb), revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
  end if;
  -- The text itself is confidential and stays out of the activity log.
  perform atomx_okr_private.log_event('performance_review', v_row.id,
    case when p_id is null then 'created' else 'updated' end, p_actor, v_name, null,
    jsonb_build_object('employee_id', v_row.employee_id));
  return to_jsonb(v_row);
end $$;

create function public.review_share(p_actor uuid, p_id uuid, p_expected_revision integer)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_role text; v_row public.performance_reviews;
begin
  v_name := atomx_projects_private.staff_manager_name(p_actor);
  select role into v_role from public.profiles where id = p_actor;
  select * into v_row from public.performance_reviews where id = p_id for update;
  if not found then raise exception 'Vlerësimi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_row.reviewer_id is distinct from p_actor and v_role <> 'owner' then
    raise exception 'Vlerësimin e dërgon vetëm autori ose Drejtori.' using errcode = '42501';
  end if;
  if v_row.status <> 'draft' then raise exception 'Vlerësimi është dërguar tashmë.' using errcode = '22023'; end if;
  if v_row.revision <> p_expected_revision then
    raise exception 'Vlerësimi është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if v_row.overall is null or v_row.strengths is null then
    raise exception 'Plotëso vlerësimin e përgjithshëm dhe pikat e forta para se ta dërgosh.' using errcode = '22023';
  end if;
  update public.performance_reviews set status = 'shared', shared_at = now(), revision = revision + 1,
    updated_at = now() where id = p_id returning * into v_row;
  insert into public.notifications (user_id, title, message)
  values (v_row.employee_id, 'Vlerësim i ri', format('%s të ka dërguar vlerësimin e punës.', v_name));
  perform atomx_okr_private.log_event('performance_review', p_id, 'shared', p_actor, v_name, null,
    jsonb_build_object('employee_id', v_row.employee_id));
  return to_jsonb(v_row);
end $$;

create function public.review_acknowledge(p_actor uuid, p_id uuid, p_comment text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.performance_reviews;
begin
  select coalesce(nullif(trim(full_name), ''), 'Punonjësi') into v_name
    from public.profiles where id = p_actor and is_active;
  if v_name is null then raise exception 'Nuk ke leje.' using errcode = '42501'; end if;
  select * into v_row from public.performance_reviews where id = p_id for update;
  if not found or v_row.employee_id <> p_actor or v_row.status = 'draft' then
    raise exception 'Vlerësimi nuk u gjet.' using errcode = 'P0002';
  end if;
  if v_row.status = 'acknowledged' then raise exception 'E ke konfirmuar tashmë.' using errcode = '22023'; end if;
  update public.performance_reviews set status = 'acknowledged', acknowledged_at = now(),
    employee_comment = atomx_okr_private.clean_text(p_comment, 0, 4000, 'Komenti'),
    revision = revision + 1, updated_at = now() where id = p_id returning * into v_row;
  if v_row.reviewer_id is not null then
    insert into public.notifications (user_id, title, message)
    values (v_row.reviewer_id, 'Vlerësimi u lexua', format('%s e ka lexuar vlerësimin.', v_name));
  end if;
  perform atomx_okr_private.log_event('performance_review', p_id, 'acknowledged', p_actor, v_name, null,
    jsonb_build_object('employee_id', v_row.employee_id));
  return to_jsonb(v_row);
end $$;

revoke all on function public.team_save(uuid,uuid,text,uuid,uuid[],boolean) from public, anon, authenticated;
revoke all on function public.review_save(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.review_share(uuid,uuid,integer) from public, anon, authenticated;
revoke all on function public.review_acknowledge(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.team_save(uuid,uuid,text,uuid,uuid[],boolean) to service_role;
grant execute on function public.review_save(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.review_share(uuid,uuid,integer) to service_role;
grant execute on function public.review_acknowledge(uuid,uuid,text) to service_role;

notify pgrst, 'reload schema';
commit;
