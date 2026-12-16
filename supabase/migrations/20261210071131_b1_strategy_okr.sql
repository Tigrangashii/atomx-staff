-- Phase B1: company strategy, objectives, key results and verified measurements.
-- Additive only. Reads go through RLS; every write goes through the RPCs below,
-- callable only by the server (service_role) with the actor taken from the session.
-- Rollback (DEV): drop the RPCs, then the tables in reverse order, then the schema.
begin;
set local lock_timeout = '5s';

create schema if not exists atomx_okr_private;
revoke all on schema atomx_okr_private from public;
grant usage on schema atomx_okr_private to authenticated, service_role;

-- ------------------------------------------------------------------ tables
create table public.company_profile (
  id smallint primary key default 1 check (id = 1),
  vision text check (char_length(vision) <= 4000),
  mission text check (char_length(mission) <= 4000),
  reporting_currency char(3) not null default 'EUR'
    check (reporting_currency in ('EUR','CHF','USD')),
  revision integer not null default 0,
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);
-- Empty singleton: vision and mission stay unknown until management writes them.
insert into public.company_profile (id) values (1);

create table public.strategy_periods (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('annual','quarter','month')),
  label text not null check (char_length(btrim(label)) between 1 and 120),
  starts_on date not null,
  ends_on date not null,
  parent_id uuid references public.strategy_periods(id) on delete restrict,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  check (ends_on >= starts_on),
  check (parent_id is null or parent_id <> id),
  unique (kind, starts_on, ends_on)
);
create index strategy_periods_parent_idx on public.strategy_periods(parent_id);

create table public.objectives (
  id uuid primary key default gen_random_uuid(),
  period_id uuid not null references public.strategy_periods(id) on delete restrict,
  parent_id uuid references public.objectives(id) on delete restrict,
  level text not null check (level in ('company','department','product','individual')),
  department_id uuid references public.departments(id) on delete set null,
  project_id uuid references public.projects(id) on delete set null,
  owner_id uuid references public.profiles(id) on delete set null,
  title text not null check (char_length(btrim(title)) between 3 and 200),
  description text check (char_length(description) <= 4000),
  status text not null default 'draft' check (status in ('draft','active','closed','cancelled')),
  confidence numeric(3,2) check (confidence between 0 and 1),
  approved_by uuid references public.profiles(id) on delete set null,
  approved_at timestamptz,
  closed_reason text check (char_length(closed_reason) <= 1000),
  revision integer not null default 0,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (parent_id is null or parent_id <> id)
);
create index objectives_period_idx on public.objectives(period_id);
create index objectives_parent_idx on public.objectives(parent_id);
create index objectives_owner_idx on public.objectives(owner_id);
create index objectives_project_idx on public.objectives(project_id);
create index objectives_department_idx on public.objectives(department_id);

create table public.key_results (
  id uuid primary key default gen_random_uuid(),
  objective_id uuid not null references public.objectives(id) on delete restrict,
  owner_id uuid references public.profiles(id) on delete set null,
  title text not null check (char_length(btrim(title)) between 3 and 200),
  metric_kind text not null check (metric_kind in ('number','percent','currency')),
  unit text check (char_length(unit) <= 30),
  currency char(3) check (currency in ('EUR','CHF','USD')),
  -- increase/decrease: progress from baseline to target.
  -- at_least/at_most: target is a threshold that must hold.
  direction text not null check (direction in ('increase','decrease','at_least','at_most')),
  baseline numeric(18,4),
  target numeric(18,4) not null,
  due_on date,
  weight numeric(6,2) not null default 1 check (weight > 0 and weight <= 100),
  status text not null default 'active' check (status in ('active','cancelled')),
  revision integer not null default 0,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((metric_kind = 'currency') = (currency is not null)),
  check (direction not in ('increase','decrease') or baseline is not null),
  check (direction <> 'increase' or target > baseline),
  check (direction <> 'decrease' or target < baseline)
);
create index key_results_objective_idx on public.key_results(objective_id);
create index key_results_owner_idx on public.key_results(owner_id);

create table public.key_result_measurements (
  id uuid primary key default gen_random_uuid(),
  key_result_id uuid not null references public.key_results(id) on delete restrict,
  value numeric(18,4) not null,
  measured_on date not null,
  evidence_note text not null check (char_length(btrim(evidence_note)) between 3 and 2000),
  evidence_url text check (evidence_url ~ '^https://' and char_length(evidence_url) <= 500),
  status text not null default 'submitted' check (status in ('submitted','verified','rejected')),
  submitted_by uuid references public.profiles(id) on delete set null,
  submitted_at timestamptz not null default now(),
  reviewed_by uuid references public.profiles(id) on delete set null,
  reviewed_at timestamptz,
  review_note text check (char_length(review_note) <= 1000),
  revision integer not null default 0
);
create index kr_measurements_kr_idx on public.key_result_measurements(key_result_id, status, measured_on desc);
create index kr_measurements_submitter_idx on public.key_result_measurements(submitted_by);

-- Shared, append-only audit trail for Business OS modules (HR keeps hr_case_events).
create table public.business_events (
  id uuid primary key default gen_random_uuid(),
  entity_type text not null check (char_length(entity_type) <= 60),
  entity_id uuid not null,
  action text not null check (char_length(action) <= 60),
  actor_id uuid references public.profiles(id) on delete set null,
  actor_name text not null,
  reason text check (char_length(reason) <= 1000),
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index business_events_entity_idx on public.business_events(entity_type, entity_id, created_at);
create index business_events_actor_idx on public.business_events(actor_id);

create function atomx_okr_private.guard_business_event() returns trigger
language plpgsql security invoker set search_path = pg_catalog, public as $$
begin
  -- Only the FK "on delete set null" for a deleted staff member may touch a row.
  if tg_op = 'UPDATE' and new.actor_id is null
     and (to_jsonb(new) - 'actor_id') = (to_jsonb(old) - 'actor_id') then
    return new;
  end if;
  raise exception 'Historia e ndryshimeve nuk mund të ndryshohet.' using errcode = '42501';
end $$;
create trigger business_events_append_only before update or delete on public.business_events
for each row execute function atomx_okr_private.guard_business_event();

-- ------------------------------------------------------------------ read access
create function atomx_okr_private.is_active_staff() returns boolean
language sql stable security definer set search_path = pg_catalog, public as $$
  select exists (select 1 from public.profiles where id = (select auth.uid()) and is_active)
$$;
create function atomx_okr_private.is_active_owner() returns boolean
language sql stable security definer set search_path = pg_catalog, public as $$
  select exists (select 1 from public.profiles
                 where id = (select auth.uid()) and is_active and role = 'owner')
$$;
-- Director and HR read the whole strategy; staff read non-draft objectives
-- they own or for which they own a key result. Definer avoids RLS recursion.
create function atomx_okr_private.can_read_objective(p_objective uuid) returns boolean
language sql stable security definer set search_path = pg_catalog, public as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.is_active and (
      p.role in ('owner','manager')
      or exists (
        select 1 from public.objectives o
        where o.id = p_objective and o.status <> 'draft' and (
          o.owner_id = p.id
          or exists (select 1 from public.key_results k
                     where k.objective_id = o.id and k.owner_id = p.id))))
  )
$$;
revoke all on function atomx_okr_private.is_active_staff() from public, anon;
revoke all on function atomx_okr_private.is_active_owner() from public, anon;
revoke all on function atomx_okr_private.can_read_objective(uuid) from public, anon;
revoke all on function atomx_okr_private.guard_business_event() from public, anon, authenticated;
grant execute on function atomx_okr_private.is_active_staff() to authenticated, service_role;
grant execute on function atomx_okr_private.is_active_owner() to authenticated, service_role;
grant execute on function atomx_okr_private.can_read_objective(uuid) to authenticated, service_role;

alter table public.company_profile enable row level security;
alter table public.strategy_periods enable row level security;
alter table public.objectives enable row level security;
alter table public.key_results enable row level security;
alter table public.key_result_measurements enable row level security;
alter table public.business_events enable row level security;

create policy company_profile_read on public.company_profile for select to authenticated
  using (atomx_okr_private.is_active_staff());
create policy strategy_periods_read on public.strategy_periods for select to authenticated
  using (atomx_okr_private.is_active_staff());
create policy objectives_read on public.objectives for select to authenticated
  using (atomx_okr_private.can_read_objective(id));
create policy key_results_read on public.key_results for select to authenticated
  using (atomx_okr_private.can_read_objective(objective_id));
create policy kr_measurements_read on public.key_result_measurements for select to authenticated
  using (exists (select 1 from public.key_results k
                 where k.id = key_result_id
                   and atomx_okr_private.can_read_objective(k.objective_id)));
create policy business_events_read on public.business_events for select to authenticated
  using (atomx_okr_private.is_active_owner());

-- Browsers read only; no direct writes for any client role.
revoke all on public.company_profile, public.strategy_periods, public.objectives,
  public.key_results, public.key_result_measurements, public.business_events
  from anon, authenticated;
grant select on public.company_profile, public.strategy_periods, public.objectives,
  public.key_results, public.key_result_measurements, public.business_events
  to authenticated;
grant select, insert, update on public.company_profile, public.strategy_periods,
  public.objectives, public.key_results, public.key_result_measurements to service_role;
grant select, insert on public.business_events to service_role;
grant select, insert on public.notifications to service_role;

-- ------------------------------------------------------------------ helpers
create function atomx_okr_private.owner_name(p_actor uuid) returns text
language plpgsql security invoker set search_path = pg_catalog, public as $$
declare v text;
begin
  select coalesce(nullif(btrim(full_name), ''), 'Drejtori') into v
  from public.profiles where id = p_actor and is_active and role = 'owner' for share;
  if not found then
    raise exception 'Vetëm Drejtori mund ta bëjë këtë veprim.' using errcode = '42501';
  end if;
  return v;
end $$;

create function atomx_okr_private.log_event(
  p_type text, p_id uuid, p_action text, p_actor uuid, p_actor_name text,
  p_reason text, p_details jsonb
) returns void language sql security invoker set search_path = pg_catalog, public as $$
  insert into public.business_events (entity_type, entity_id, action, actor_id, actor_name, reason, details)
  values (p_type, p_id, p_action, p_actor, p_actor_name, p_reason, coalesce(p_details, '{}'::jsonb));
$$;

create function atomx_okr_private.clean_text(p_value text, p_min integer, p_max integer, p_label text)
returns text language plpgsql immutable set search_path = pg_catalog as $$
declare v text := nullif(btrim(p_value), '');
begin
  if v is null and p_min = 0 then return null; end if;
  if v is null or char_length(v) < p_min or char_length(v) > p_max then
    raise exception '% duhet të ketë % deri % karaktere.', p_label, greatest(p_min, 1), p_max
      using errcode = '22023';
  end if;
  return v;
end $$;

revoke all on function atomx_okr_private.owner_name(uuid) from public, anon, authenticated;
revoke all on function atomx_okr_private.log_event(text,uuid,text,uuid,text,text,jsonb) from public, anon, authenticated;
revoke all on function atomx_okr_private.clean_text(text,integer,integer,text) from public, anon, authenticated;
grant execute on function atomx_okr_private.owner_name(uuid) to service_role;
grant execute on function atomx_okr_private.log_event(text,uuid,text,uuid,text,text,jsonb) to service_role;
grant execute on function atomx_okr_private.clean_text(text,integer,integer,text) to service_role;

-- ------------------------------------------------------------------ RPCs
create function public.okr_save_company_profile(
  p_actor uuid, p_expected_revision integer, p_vision text, p_mission text, p_currency text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.company_profile; v_row public.company_profile;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if p_currency is null or p_currency not in ('EUR','CHF','USD') then
    raise exception 'Zgjidh monedhën raportuese: EUR, CHF ose USD.' using errcode = '22023';
  end if;
  select * into v_old from public.company_profile where id = 1 for update;
  if v_old.revision <> p_expected_revision then
    raise exception 'Vizioni është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  update public.company_profile set
    vision = atomx_okr_private.clean_text(p_vision, 0, 4000, 'Vizioni'),
    mission = atomx_okr_private.clean_text(p_mission, 0, 4000, 'Misioni'),
    reporting_currency = p_currency,
    revision = revision + 1, updated_by = p_actor, updated_at = now()
  where id = 1 returning * into v_row;
  perform atomx_okr_private.log_event('company_profile', '00000000-0000-0000-0000-000000000001',
    'updated', p_actor, v_name, null, jsonb_build_object('before', to_jsonb(v_old), 'after', to_jsonb(v_row)));
  return to_jsonb(v_row);
end $$;

create function public.okr_save_period(
  p_actor uuid, p_id uuid, p_kind text, p_label text, p_starts date, p_ends date, p_parent uuid
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_label text; v_parent public.strategy_periods;
  v_old public.strategy_periods; v_row public.strategy_periods;
  v_rank constant jsonb := '{"annual":3,"quarter":2,"month":1}';
  v_max constant jsonb := '{"annual":366,"quarter":92,"month":31}';
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if p_kind is null or not (v_rank ? p_kind) then
    raise exception 'Zgjidh llojin e periudhës.' using errcode = '22023';
  end if;
  v_label := atomx_okr_private.clean_text(p_label, 1, 120, 'Emri i periudhës');
  if p_starts is null or p_ends is null or p_ends < p_starts then
    raise exception 'Data e mbarimit duhet të jetë pas datës së fillimit.' using errcode = '22023';
  end if;
  if p_ends - p_starts + 1 > (v_max ->> p_kind)::integer then
    raise exception 'Periudha është më e gjatë se sa lejohet për këtë lloj.' using errcode = '22023';
  end if;
  if p_parent is not null then
    select * into v_parent from public.strategy_periods where id = p_parent;
    if not found then raise exception 'Periudha prind nuk u gjet.' using errcode = 'P0002'; end if;
    if (v_rank ->> v_parent.kind)::integer <= (v_rank ->> p_kind)::integer
       or p_starts < v_parent.starts_on or p_ends > v_parent.ends_on then
      raise exception 'Periudha duhet të jetë brenda një periudhe prind më të gjerë.' using errcode = '22023';
    end if;
  end if;
  if p_id is null then
    insert into public.strategy_periods (kind, label, starts_on, ends_on, parent_id, created_by)
    values (p_kind, v_label, p_starts, p_ends, p_parent, p_actor) returning * into v_row;
    perform atomx_okr_private.log_event('strategy_period', v_row.id, 'created', p_actor, v_name, null, to_jsonb(v_row));
  else
    select * into v_old from public.strategy_periods where id = p_id for update;
    if not found then raise exception 'Periudha nuk u gjet.' using errcode = 'P0002'; end if;
    if p_parent = p_id then raise exception 'Periudha nuk mund të jetë prind i vetvetes.' using errcode = '22023'; end if;
    update public.strategy_periods set kind = p_kind, label = v_label, starts_on = p_starts,
      ends_on = p_ends, parent_id = p_parent where id = p_id returning * into v_row;
    perform atomx_okr_private.log_event('strategy_period', p_id, 'updated', p_actor, v_name, null,
      jsonb_build_object('before', to_jsonb(v_old), 'after', to_jsonb(v_row)));
  end if;
  return to_jsonb(v_row);
exception when unique_violation then
  raise exception 'Ekziston tashmë një periudhë e këtij lloji me të njëjtat data.' using errcode = 'PT409';
end $$;

create function public.okr_save_objective(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare
  v_name text; v_old public.objectives; v_row public.objectives;
  v_period uuid; v_parent uuid; v_level text; v_dept uuid; v_project uuid; v_owner uuid;
  v_title text; v_desc text; v_conf numeric;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if jsonb_typeof(p_data) is distinct from 'object' then
    raise exception 'Të dhëna të pavlefshme.' using errcode = '22023';
  end if;
  v_period := (p_data ->> 'period_id')::uuid;
  v_parent := (p_data ->> 'parent_id')::uuid;
  v_level := p_data ->> 'level';
  v_dept := (p_data ->> 'department_id')::uuid;
  v_project := (p_data ->> 'project_id')::uuid;
  v_owner := (p_data ->> 'owner_id')::uuid;
  v_title := atomx_okr_private.clean_text(p_data ->> 'title', 3, 200, 'Titulli');
  v_desc := atomx_okr_private.clean_text(p_data ->> 'description', 0, 4000, 'Përshkrimi');
  v_conf := (p_data ->> 'confidence')::numeric;

  if v_level is null or v_level not in ('company','department','product','individual') then
    raise exception 'Zgjidh nivelin e objektivit.' using errcode = '22023';
  end if;
  if v_level = 'department' and v_dept is null then
    raise exception 'Objektivi i departamentit kërkon departamentin.' using errcode = '22023';
  end if;
  if v_level = 'product' and v_project is null then
    raise exception 'Objektivi i produktit kërkon produktin ose projektin.' using errcode = '22023';
  end if;
  if v_conf is not null and (v_conf < 0 or v_conf > 1) then
    raise exception 'Besueshmëria duhet të jetë nga 0 deri 100%%.' using errcode = '22023';
  end if;
  perform 1 from public.strategy_periods where id = v_period;
  if not found then raise exception 'Zgjidh periudhën e objektivit.' using errcode = '22023'; end if;
  if v_owner is null then raise exception 'Zgjidh përgjegjësin e objektivit.' using errcode = '22023'; end if;
  perform 1 from public.profiles where id = v_owner and is_active for share;
  if not found then
    raise exception 'Përgjegjësi duhet të jetë anëtar aktiv i stafit.' using errcode = '22023';
  end if;
  if v_dept is not null then
    perform 1 from public.departments where id = v_dept;
    if not found then raise exception 'Departamenti nuk u gjet.' using errcode = 'P0002'; end if;
  end if;
  if v_project is not null then
    perform 1 from public.projects where id = v_project;
    if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  end if;
  if v_parent is not null then
    perform 1 from public.objectives where id = v_parent and status <> 'cancelled' for share;
    if not found then raise exception 'Objektivi prind nuk u gjet ose është anuluar.' using errcode = '22023'; end if;
  end if;

  if p_id is null then
    insert into public.objectives (period_id, parent_id, level, department_id, project_id, owner_id,
      title, description, confidence, created_by)
    values (v_period, v_parent, v_level, case when v_level = 'department' then v_dept end,
      case when v_level = 'product' then v_project end, v_owner, v_title, v_desc, v_conf, p_actor)
    returning * into v_row;
    perform atomx_okr_private.log_event('objective', v_row.id, 'created', p_actor, v_name, null, to_jsonb(v_row));
  else
    select * into v_old from public.objectives where id = p_id for update;
    if not found then raise exception 'Objektivi nuk u gjet.' using errcode = 'P0002'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Objektivi është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
    end if;
    if v_old.status in ('closed','cancelled') then
      raise exception 'Objektivi i mbyllur ose i anuluar nuk mund të ndryshohet.' using errcode = '22023';
    end if;
    if v_parent is not null and exists (
      with recursive descendants as (
        select id from public.objectives where id = p_id
        union all
        select o.id from public.objectives o join descendants d on o.parent_id = d.id
      ) select 1 from descendants where id = v_parent) then
      raise exception 'Objektivi prind nuk mund të jetë vetë ky objektiv ose një nën-objektiv i tij.' using errcode = '22023';
    end if;
    update public.objectives set period_id = v_period, parent_id = v_parent, level = v_level,
      department_id = case when v_level = 'department' then v_dept end,
      project_id = case when v_level = 'product' then v_project end,
      owner_id = v_owner, title = v_title, description = v_desc, confidence = v_conf,
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
    perform atomx_okr_private.log_event('objective', p_id, 'updated', p_actor, v_name, null,
      jsonb_build_object('before', to_jsonb(v_old), 'after', to_jsonb(v_row)));
  end if;
  return to_jsonb(v_row);
end $$;

create function public.okr_set_objective_status(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_status text, p_reason text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.objectives; v_row public.objectives; v_reason text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_old from public.objectives where id = p_id for update;
  if not found then raise exception 'Objektivi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Objektivi është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if not ((v_old.status = 'draft' and p_status in ('active','cancelled'))
       or (v_old.status = 'active' and p_status in ('closed','cancelled'))
       or (v_old.status = 'closed' and p_status = 'active')) then
    raise exception 'Ky ndryshim statusi nuk lejohet.' using errcode = '22023';
  end if;
  v_reason := atomx_okr_private.clean_text(p_reason,
    case when p_status in ('closed','cancelled') or v_old.status = 'closed' then 3 else 0 end,
    1000, 'Arsyeja');
  if p_status = 'active' and not exists (
    select 1 from public.key_results where objective_id = p_id and status = 'active') then
    raise exception 'Shto të paktën një Key Result të matshëm para aprovimit.' using errcode = '22023';
  end if;
  update public.objectives set status = p_status,
    approved_by = case when v_old.status = 'draft' and p_status = 'active' then p_actor else approved_by end,
    approved_at = case when v_old.status = 'draft' and p_status = 'active' then now() else approved_at end,
    closed_reason = case when p_status in ('closed','cancelled') then v_reason end,
    revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_row;
  perform atomx_okr_private.log_event('objective', p_id, 'status_' || p_status, p_actor, v_name, v_reason,
    jsonb_build_object('from', v_old.status, 'to', p_status));
  return to_jsonb(v_row);
end $$;

create function public.okr_save_key_result(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb, p_reason text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare
  v_name text; v_old public.key_results; v_row public.key_results; v_objective uuid;
  v_obj_status text; v_owner uuid; v_title text; v_kind text; v_unit text; v_currency text;
  v_direction text; v_baseline numeric; v_target numeric; v_due date; v_weight numeric;
  v_status text; v_reason text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if jsonb_typeof(p_data) is distinct from 'object' then
    raise exception 'Të dhëna të pavlefshme.' using errcode = '22023';
  end if;
  v_owner := (p_data ->> 'owner_id')::uuid;
  v_title := atomx_okr_private.clean_text(p_data ->> 'title', 3, 200, 'Titulli');
  v_kind := p_data ->> 'metric_kind';
  v_unit := atomx_okr_private.clean_text(p_data ->> 'unit', 0, 30, 'Njësia');
  v_currency := nullif(p_data ->> 'currency', '');
  v_direction := p_data ->> 'direction';
  v_baseline := (p_data ->> 'baseline')::numeric;
  v_target := (p_data ->> 'target')::numeric;
  v_due := (p_data ->> 'due_on')::date;
  v_weight := coalesce((p_data ->> 'weight')::numeric, 1);
  v_status := coalesce(p_data ->> 'status', 'active');

  if v_kind is null or v_kind not in ('number','percent','currency') then
    raise exception 'Zgjidh llojin e metrikës.' using errcode = '22023';
  end if;
  if v_kind = 'currency' and (v_currency is null or v_currency not in ('EUR','CHF','USD')) then
    raise exception 'Metrika monetare kërkon monedhën EUR, CHF ose USD.' using errcode = '22023';
  end if;
  if v_kind <> 'currency' then v_currency := null; end if;
  if v_direction is null or v_direction not in ('increase','decrease','at_least','at_most') then
    raise exception 'Zgjidh drejtimin e matjes.' using errcode = '22023';
  end if;
  if v_target is null then raise exception 'Vendos vlerën synim.' using errcode = '22023'; end if;
  if v_direction in ('increase','decrease') and v_baseline is null then
    raise exception 'Rritja ose ulja kërkon vlerën bazë.' using errcode = '22023';
  end if;
  if v_direction = 'increase' and v_target <= v_baseline then
    raise exception 'Për rritje, synimi duhet të jetë më i madh se vlera bazë.' using errcode = '22023';
  end if;
  if v_direction = 'decrease' and v_target >= v_baseline then
    raise exception 'Për ulje, synimi duhet të jetë më i vogël se vlera bazë.' using errcode = '22023';
  end if;
  if v_weight <= 0 or v_weight > 100 then
    raise exception 'Pesha duhet të jetë më e madhe se 0 dhe deri 100.' using errcode = '22023';
  end if;
  if v_status not in ('active','cancelled') then
    raise exception 'Status i pavlefshëm.' using errcode = '22023';
  end if;
  if v_owner is null then raise exception 'Zgjidh përgjegjësin e Key Result.' using errcode = '22023'; end if;
  perform 1 from public.profiles where id = v_owner and is_active for share;
  if not found then
    raise exception 'Përgjegjësi duhet të jetë anëtar aktiv i stafit.' using errcode = '22023';
  end if;

  if p_id is null then
    v_objective := (p_data ->> 'objective_id')::uuid;
  else
    select * into v_old from public.key_results where id = p_id for update;
    if not found then raise exception 'Key Result nuk u gjet.' using errcode = 'P0002'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Key Result është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
    end if;
    v_objective := v_old.objective_id;
  end if;
  select status into v_obj_status from public.objectives where id = v_objective for share;
  if not found then raise exception 'Objektivi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_obj_status in ('closed','cancelled') then
    raise exception 'Objektivi i mbyllur ose i anuluar nuk mund të ndryshohet.' using errcode = '22023';
  end if;
  -- Approved targets may change, but never silently.
  v_reason := atomx_okr_private.clean_text(p_reason,
    case when v_obj_status = 'active' then 3 else 0 end, 1000, 'Arsyeja e ndryshimit');

  if p_id is null then
    insert into public.key_results (objective_id, owner_id, title, metric_kind, unit, currency,
      direction, baseline, target, due_on, weight, status, created_by)
    values (v_objective, v_owner, v_title, v_kind, v_unit, v_currency, v_direction,
      case when v_direction in ('increase','decrease') then v_baseline end,
      v_target, v_due, v_weight, v_status, p_actor)
    returning * into v_row;
    perform atomx_okr_private.log_event('key_result', v_row.id, 'created', p_actor, v_name, v_reason, to_jsonb(v_row));
  else
    if exists (select 1 from public.key_result_measurements
               where key_result_id = p_id and status = 'verified')
       and (v_kind <> v_old.metric_kind or v_direction <> v_old.direction
            or v_currency is distinct from v_old.currency
            or (case when v_direction in ('increase','decrease') then v_baseline end) is distinct from v_old.baseline) then
      raise exception 'Pas matjeve të verifikuara nuk ndryshohen lloji, monedha, drejtimi apo vlera bazë.' using errcode = '22023';
    end if;
    update public.key_results set owner_id = v_owner, title = v_title, metric_kind = v_kind,
      unit = v_unit, currency = v_currency, direction = v_direction,
      baseline = case when v_direction in ('increase','decrease') then v_baseline end,
      target = v_target, due_on = v_due, weight = v_weight, status = v_status,
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
    perform atomx_okr_private.log_event('key_result', p_id, 'updated', p_actor, v_name, v_reason,
      jsonb_build_object('before', to_jsonb(v_old), 'after', to_jsonb(v_row)));
  end if;
  return to_jsonb(v_row);
end $$;

create function public.okr_submit_measurement(
  p_actor uuid, p_key_result uuid, p_value numeric, p_measured_on date, p_note text, p_url text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_role public.user_role; v_name text; v_kr public.key_results; v_obj_status text;
  v_note text; v_url text; v_row public.key_result_measurements;
begin
  select role, coalesce(nullif(btrim(full_name), ''), 'Përdorues') into v_role, v_name
  from public.profiles where id = p_actor and is_active for share;
  if not found then raise exception 'Nuk ke qasje.' using errcode = '42501'; end if;
  select * into v_kr from public.key_results where id = p_key_result for share;
  if not found then raise exception 'Key Result nuk u gjet.' using errcode = 'P0002'; end if;
  if v_role <> 'owner' and v_kr.owner_id is distinct from p_actor then
    raise exception 'Vetëm përgjegjësi i Key Result ose Drejtori mund të dorëzojë matje.' using errcode = '42501';
  end if;
  select status into v_obj_status from public.objectives where id = v_kr.objective_id for share;
  if v_obj_status <> 'active' or v_kr.status <> 'active' then
    raise exception 'Matjet pranohen vetëm për objektiva të aprovuar dhe Key Results aktivë.' using errcode = '22023';
  end if;
  if p_value is null then raise exception 'Vendos vlerën e matur.' using errcode = '22023'; end if;
  if p_measured_on is null or p_measured_on > (now() at time zone 'Europe/Budapest')::date
     or p_measured_on < date '2000-01-01' then
    raise exception 'Data e matjes duhet të jetë e vlefshme dhe jo në të ardhmen.' using errcode = '22023';
  end if;
  v_note := atomx_okr_private.clean_text(p_note, 3, 2000, 'Evidenca');
  v_url := nullif(btrim(p_url), '');
  if v_url is not null and (v_url !~ '^https://' or char_length(v_url) > 500) then
    raise exception 'Lidhja e evidencës duhet të fillojë me https://.' using errcode = '22023';
  end if;
  insert into public.key_result_measurements (key_result_id, value, measured_on, evidence_note,
    evidence_url, submitted_by)
  values (p_key_result, p_value, p_measured_on, v_note, v_url, p_actor) returning * into v_row;
  perform atomx_okr_private.log_event('key_result_measurement', v_row.id, 'submitted', p_actor, v_name,
    null, to_jsonb(v_row));
  insert into public.notifications (user_id, title, message)
  select id, 'Matje e re për verifikim',
    format('%s dorëzoi një matje për "%s".', v_name, v_kr.title)
  from public.profiles where role = 'owner' and is_active and id <> p_actor;
  return to_jsonb(v_row);
end $$;

create function public.okr_review_measurement(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_action text, p_note text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.key_result_measurements; v_row public.key_result_measurements;
  v_note text; v_title text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if p_action is null or p_action not in ('verify','reject') then
    raise exception 'Veprim i pavlefshëm.' using errcode = '22023';
  end if;
  select * into v_old from public.key_result_measurements where id = p_id for update;
  if not found then raise exception 'Matja nuk u gjet.' using errcode = 'P0002'; end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Matja është shqyrtuar ose ndryshuar. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if v_old.status <> 'submitted' then
    raise exception 'Kjo matje është shqyrtuar tashmë.' using errcode = 'PT409';
  end if;
  v_note := atomx_okr_private.clean_text(p_note, case when p_action = 'reject' then 3 else 0 end,
    1000, 'Arsyeja');
  update public.key_result_measurements set
    status = case when p_action = 'verify' then 'verified' else 'rejected' end,
    reviewed_by = p_actor, reviewed_at = now(), review_note = v_note, revision = revision + 1
  where id = p_id returning * into v_row;
  select title into v_title from public.key_results where id = v_old.key_result_id;
  perform atomx_okr_private.log_event('key_result_measurement', p_id, p_action, p_actor, v_name, v_note,
    jsonb_build_object('self_review', v_old.submitted_by = p_actor, 'value', v_old.value));
  if v_old.submitted_by is not null and v_old.submitted_by <> p_actor then
    insert into public.notifications (user_id, title, message)
    values (v_old.submitted_by,
      case when p_action = 'verify' then 'Matja u verifikua' else 'Matja u refuzua' end,
      format('Matja për "%s" u %s nga %s.%s', v_title,
        case when p_action = 'verify' then 'verifikua' else 'refuzua' end, v_name,
        case when v_note is not null then ' Arsyeja: ' || v_note else '' end));
  end if;
  return to_jsonb(v_row);
end $$;

revoke all on function public.okr_save_company_profile(uuid,integer,text,text,text) from public, anon, authenticated;
revoke all on function public.okr_save_period(uuid,uuid,text,text,date,date,uuid) from public, anon, authenticated;
revoke all on function public.okr_save_objective(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.okr_set_objective_status(uuid,uuid,integer,text,text) from public, anon, authenticated;
revoke all on function public.okr_save_key_result(uuid,uuid,integer,jsonb,text) from public, anon, authenticated;
revoke all on function public.okr_submit_measurement(uuid,uuid,numeric,date,text,text) from public, anon, authenticated;
revoke all on function public.okr_review_measurement(uuid,uuid,integer,text,text) from public, anon, authenticated;
grant execute on function public.okr_save_company_profile(uuid,integer,text,text,text) to service_role;
grant execute on function public.okr_save_period(uuid,uuid,text,text,date,date,uuid) to service_role;
grant execute on function public.okr_save_objective(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.okr_set_objective_status(uuid,uuid,integer,text,text) to service_role;
grant execute on function public.okr_save_key_result(uuid,uuid,integer,jsonb,text) to service_role;
grant execute on function public.okr_submit_measurement(uuid,uuid,numeric,date,text,text) to service_role;
grant execute on function public.okr_review_measurement(uuid,uuid,integer,text,text) to service_role;

notify pgrst, 'reload schema';
commit;
