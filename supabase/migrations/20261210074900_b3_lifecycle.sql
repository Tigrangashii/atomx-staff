-- Phase B3: configurable lifecycle templates and per-project phases.
-- Additive only. Phases may overlap; nothing forces a waterfall order.
begin;
set local lock_timeout = '5s';

create table public.lifecycle_templates (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  project_type text not null,
  name text not null
);

create table public.lifecycle_template_phases (
  id uuid primary key default gen_random_uuid(),
  template_id uuid not null references public.lifecycle_templates(id) on delete cascade,
  position integer not null,
  name text not null,
  deliverables text[] not null default '{}',
  unique (template_id, position)
);

create table public.project_phases (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  position integer not null,
  name text not null check (char_length(name) between 2 and 160),
  status text not null default 'not_started'
    check (status in ('not_started','in_progress','paused','completed','skipped')),
  owner_id uuid references public.profiles(id) on delete set null,
  planned_start date,
  planned_end date,
  actual_start date,
  actual_end date,
  entry_criteria text check (char_length(entry_criteria) <= 2000),
  exit_criteria text check (char_length(exit_criteria) <= 2000),
  success_criteria text check (char_length(success_criteria) <= 2000),
  dependencies text check (char_length(dependencies) <= 2000),
  risks text check (char_length(risks) <= 2000),
  status_reason text,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (project_id, position),
  check (planned_end is null or planned_start is null or planned_end >= planned_start)
);
create index project_phases_owner_idx on public.project_phases(owner_id);

-- Money is confidential: separate table, Director-only. NULL means unknown, never 0.
create table public.project_phase_finance (
  phase_id uuid primary key references public.project_phases(id) on delete cascade,
  currency text not null check (currency in ('EUR','CHF','USD')),
  approved_budget numeric(18,2) check (approved_budget >= 0),
  actual_cost numeric(18,2) check (actual_cost >= 0)
);

create table public.project_phase_deliverables (
  id uuid primary key default gen_random_uuid(),
  phase_id uuid not null references public.project_phases(id) on delete cascade,
  position integer not null,
  title text not null check (char_length(title) between 2 and 200),
  done boolean not null default false,
  evidence_note text check (char_length(evidence_note) <= 2000),
  evidence_url text check (evidence_url is null or (evidence_url like 'https://%' and char_length(evidence_url) <= 500)),
  done_by uuid references public.profiles(id) on delete set null,
  done_at timestamptz,
  revision integer not null default 0,
  unique (phase_id, position)
);
create index project_phase_deliverables_done_by_idx on public.project_phase_deliverables(done_by);

create table public.project_decisions (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  decision text not null check (decision in ('proceed','pause','pivot','terminate')),
  reason text not null,
  decided_by uuid references public.profiles(id) on delete set null,
  decided_by_name text not null,
  decided_at timestamptz not null default now()
);
create index project_decisions_project_idx on public.project_decisions(project_id, decided_at desc);
create index project_decisions_actor_idx on public.project_decisions(decided_by);

-- Same visibility as the existing project policies.
create function atomx_projects_private.can_read_project(p_project uuid) returns boolean
language sql stable security definer set search_path = pg_catalog, public as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.is_active and (
      p.role = 'owner'
      or exists (
        select 1 from public.projects pr
        where pr.id = p_project and pr.is_active and (
          p.role = 'manager'
          or exists (select 1 from public.project_assignments a
                     where a.project_id = pr.id and a.user_id = p.id))))
  )
$$;
revoke all on function atomx_projects_private.can_read_project(uuid) from public, anon;
grant execute on function atomx_projects_private.can_read_project(uuid) to authenticated, service_role;

alter table public.lifecycle_templates enable row level security;
alter table public.lifecycle_template_phases enable row level security;
alter table public.project_phases enable row level security;
alter table public.project_phase_finance enable row level security;
alter table public.project_phase_deliverables enable row level security;
alter table public.project_decisions enable row level security;

revoke all on public.lifecycle_templates, public.lifecycle_template_phases, public.project_phases,
  public.project_phase_finance, public.project_phase_deliverables, public.project_decisions
  from anon, authenticated;
grant select on public.lifecycle_templates, public.lifecycle_template_phases, public.project_phases,
  public.project_phase_finance, public.project_phase_deliverables, public.project_decisions
  to authenticated;
grant all on public.lifecycle_templates, public.lifecycle_template_phases, public.project_phases,
  public.project_phase_finance, public.project_phase_deliverables, public.project_decisions
  to service_role;

create policy lifecycle_templates_read on public.lifecycle_templates for select to authenticated
  using (atomx_okr_private.is_active_staff());
create policy lifecycle_template_phases_read on public.lifecycle_template_phases for select to authenticated
  using (atomx_okr_private.is_active_staff());
create policy project_phases_read on public.project_phases for select to authenticated
  using (atomx_projects_private.can_read_project(project_id));
create policy project_phase_finance_read on public.project_phase_finance for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy project_phase_deliverables_read on public.project_phase_deliverables for select to authenticated
  using (exists (select 1 from public.project_phases f
                 where f.id = phase_id and atomx_projects_private.can_read_project(f.project_id)));
create policy project_decisions_read on public.project_decisions for select to authenticated
  using (atomx_projects_private.can_read_project(project_id));

-- ------------------------------------------------------------------ RPCs
create function public.lifecycle_apply_template(p_actor uuid, p_project uuid, p_template uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_type text; v_template public.lifecycle_templates;
        v_phase record; v_id uuid; v_count integer := 0;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select project_type into v_type from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  select * into v_template from public.lifecycle_templates where id = p_template;
  if not found then raise exception 'Shablloni nuk u gjet.' using errcode = 'P0002'; end if;
  if v_template.project_type <> v_type then
    raise exception 'Shablloni nuk i përket llojit të këtij projekti.' using errcode = '22023';
  end if;
  if exists (select 1 from public.project_phases where project_id = p_project) then
    raise exception 'Projekti i ka tashmë fazat.' using errcode = 'PT409';
  end if;
  for v_phase in select * from public.lifecycle_template_phases
                 where template_id = p_template order by position loop
    insert into public.project_phases (project_id, position, name)
    values (p_project, v_phase.position, v_phase.name) returning id into v_id;
    insert into public.project_phase_deliverables (phase_id, position, title)
    select v_id, d.ord, d.title
    from unnest(v_phase.deliverables) with ordinality as d(title, ord);
    v_count := v_count + 1;
  end loop;
  perform atomx_okr_private.log_event('project', p_project, 'lifecycle_applied', p_actor, v_name,
    null, jsonb_build_object('template', v_template.code, 'phases', v_count));
  return jsonb_build_object('phases', v_count);
end $$;

create function public.lifecycle_add_phase(p_actor uuid, p_project uuid, p_name text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.project_phases;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  insert into public.project_phases (project_id, position, name)
  select p_project, coalesce(max(position), 0) + 1,
         atomx_okr_private.clean_text(p_name, 2, 160, 'Emri i fazës')
  from public.project_phases where project_id = p_project
  returning * into v_row;
  perform atomx_okr_private.log_event('project_phase', v_row.id, 'created', p_actor, v_name, null,
    jsonb_build_object('name', v_row.name));
  return to_jsonb(v_row);
end $$;

create function public.lifecycle_save_phase(
  p_actor uuid, p_phase uuid, p_expected_revision integer, p_data jsonb
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.project_phases; v_row public.project_phases;
        v_owner uuid := (p_data->>'owner_id')::uuid;
        v_budget numeric := (p_data->>'approved_budget')::numeric;
        v_cost numeric := (p_data->>'actual_cost')::numeric;
        v_currency text := p_data->>'currency';
        v_start date := (p_data->>'planned_start')::date;
        v_end date := (p_data->>'planned_end')::date;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_old from public.project_phases where id = p_phase for update;
  if not found then raise exception 'Faza nuk u gjet.' using errcode = 'P0002'; end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Faza është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if v_start is not null and v_end is not null and v_end < v_start then
    raise exception 'Mbarimi i planifikuar nuk mund të jetë para fillimit.' using errcode = '22023';
  end if;
  if v_owner is not null and not exists (
    select 1 from public.profiles p where p.id = v_owner and p.is_active and (
      p.role in ('owner','manager')
      or exists (select 1 from public.project_assignments a
                 where a.project_id = v_old.project_id and a.user_id = p.id))) then
    raise exception 'Përgjegjësi duhet të jetë anëtar aktiv i projektit.' using errcode = '22023';
  end if;
  if (v_budget is not null or v_cost is not null) and v_currency is null then
    raise exception 'Zgjidh monedhën për shumat.' using errcode = '22023';
  end if;
  if v_budget < 0 or v_cost < 0 then
    raise exception 'Shumat nuk mund të jenë negative.' using errcode = '22023';
  end if;

  update public.project_phases set
    name = atomx_okr_private.clean_text(p_data->>'name', 2, 160, 'Emri i fazës'),
    owner_id = v_owner, planned_start = v_start, planned_end = v_end,
    entry_criteria = atomx_okr_private.clean_text(p_data->>'entry_criteria', 0, 2000, 'Kriteret e hyrjes'),
    exit_criteria = atomx_okr_private.clean_text(p_data->>'exit_criteria', 0, 2000, 'Kriteret e daljes'),
    success_criteria = atomx_okr_private.clean_text(p_data->>'success_criteria', 0, 2000, 'Kriteret e suksesit'),
    dependencies = atomx_okr_private.clean_text(p_data->>'dependencies', 0, 2000, 'Varësitë'),
    risks = atomx_okr_private.clean_text(p_data->>'risks', 0, 2000, 'Rreziqet'),
    revision = revision + 1, updated_at = now()
  where id = p_phase returning * into v_row;

  if v_budget is null and v_cost is null then
    delete from public.project_phase_finance where phase_id = p_phase;
  else
    insert into public.project_phase_finance (phase_id, currency, approved_budget, actual_cost)
    values (p_phase, v_currency, v_budget, v_cost)
    on conflict (phase_id) do update set currency = excluded.currency,
      approved_budget = excluded.approved_budget, actual_cost = excluded.actual_cost;
  end if;

  perform atomx_okr_private.log_event('project_phase', p_phase, 'updated', p_actor, v_name, null,
    jsonb_build_object('before', to_jsonb(v_old), 'after', to_jsonb(v_row),
                       'approved_budget', v_budget, 'actual_cost', v_cost, 'currency', v_currency));
  return to_jsonb(v_row);
end $$;

create function public.lifecycle_set_phase_status(
  p_actor uuid, p_phase uuid, p_expected_revision integer, p_status text, p_reason text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.project_phases; v_row public.project_phases;
        v_reason text; v_open integer;
        v_today date := (now() at time zone 'Europe/Budapest')::date;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_old from public.project_phases where id = p_phase for update;
  if not found then raise exception 'Faza nuk u gjet.' using errcode = 'P0002'; end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Faza është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if not coalesce(case v_old.status
      when 'not_started' then p_status in ('in_progress','skipped')
      when 'in_progress' then p_status in ('paused','completed','skipped')
      when 'paused' then p_status in ('in_progress','skipped')
      when 'completed' then p_status = 'in_progress'
      when 'skipped' then p_status = 'not_started'
    end, false) then
    raise exception 'Ky ndryshim statusi nuk lejohet.' using errcode = '22023';
  end if;
  v_reason := atomx_okr_private.clean_text(p_reason, 0, 1000, 'Arsyeja');
  if v_reason is null and (p_status in ('paused','skipped') or v_old.status in ('completed','skipped')) then
    raise exception 'Shkruaj arsyen e këtij ndryshimi.' using errcode = '22023';
  end if;
  if p_status = 'completed' then
    select count(*) into v_open from public.project_phase_deliverables
      where phase_id = p_phase and not done;
    if v_open > 0 then
      raise exception 'Faza nuk mbyllet: % dorëzime ende pa u kryer.', v_open using errcode = '22023';
    end if;
  end if;
  update public.project_phases set
    status = p_status, status_reason = v_reason,
    actual_start = case when p_status = 'in_progress' then coalesce(actual_start, v_today)
                        when p_status = 'not_started' then null else actual_start end,
    actual_end = case when p_status = 'completed' then v_today else null end,
    revision = revision + 1, updated_at = now()
  where id = p_phase returning * into v_row;
  perform atomx_okr_private.log_event('project_phase', p_phase, 'status_' || p_status, p_actor,
    v_name, v_reason, jsonb_build_object('from', v_old.status));
  return to_jsonb(v_row);
end $$;

create function public.lifecycle_add_deliverable(p_actor uuid, p_phase uuid, p_title text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_status text; v_row public.project_phase_deliverables;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select status into v_status from public.project_phases where id = p_phase for update;
  if not found then raise exception 'Faza nuk u gjet.' using errcode = 'P0002'; end if;
  if v_status in ('completed','skipped') then
    raise exception 'Rihape fazën para se të shtosh dorëzime.' using errcode = '22023';
  end if;
  insert into public.project_phase_deliverables (phase_id, position, title)
  select p_phase, coalesce(max(position), 0) + 1,
         atomx_okr_private.clean_text(p_title, 2, 200, 'Dorëzimi')
  from public.project_phase_deliverables where phase_id = p_phase
  returning * into v_row;
  perform atomx_okr_private.log_event('project_phase', p_phase, 'deliverable_added', p_actor, v_name,
    null, jsonb_build_object('title', v_row.title));
  return to_jsonb(v_row);
end $$;

-- Director or the phase owner marks a deliverable, always with evidence.
create function public.lifecycle_set_deliverable(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_done boolean, p_note text, p_url text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_actor public.profiles; v_old public.project_phase_deliverables;
        v_phase public.project_phases; v_row public.project_phase_deliverables;
        v_note text; v_url text := nullif(btrim(p_url), '');
begin
  select * into v_actor from public.profiles where id = p_actor and is_active for share;
  if not found then raise exception 'Llogaria nuk është aktive.' using errcode = '42501'; end if;
  select * into v_old from public.project_phase_deliverables where id = p_id for update;
  if not found then raise exception 'Dorëzimi nuk u gjet.' using errcode = 'P0002'; end if;
  select * into v_phase from public.project_phases where id = v_old.phase_id for share;
  if v_actor.role <> 'owner' and (
       v_phase.owner_id is distinct from p_actor
       or (v_actor.role = 'user' and not exists (
             select 1 from public.project_assignments a
             where a.project_id = v_phase.project_id and a.user_id = p_actor))) then
    raise exception 'Vetëm përgjegjësi i fazës ose Drejtori mund ta bëjë këtë.' using errcode = '42501';
  end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Dorëzimi është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if v_phase.status in ('completed','skipped') then
    raise exception 'Faza është mbyllur.' using errcode = '22023';
  end if;
  if p_done is null then raise exception 'Zgjidh gjendjen.' using errcode = '22023'; end if;
  v_note := atomx_okr_private.clean_text(p_note, case when p_done then 3 else 0 end, 2000, 'Evidenca');
  if v_url is not null and (v_url not like 'https://%' or char_length(v_url) > 500) then
    raise exception 'Lidhja duhet të fillojë me https://' using errcode = '22023';
  end if;
  update public.project_phase_deliverables set
    done = p_done,
    evidence_note = case when p_done then v_note else null end,
    evidence_url = case when p_done then v_url else null end,
    done_by = case when p_done then p_actor else null end,
    done_at = case when p_done then now() else null end,
    revision = revision + 1
  where id = p_id returning * into v_row;
  perform atomx_okr_private.log_event('project_phase', v_phase.id,
    case when p_done then 'deliverable_done' else 'deliverable_reopened' end, p_actor,
    coalesce(nullif(btrim(v_actor.full_name), ''), 'Përdoruesi'), null,
    jsonb_build_object('title', v_old.title, 'evidence', v_note, 'url', v_url));
  return to_jsonb(v_row);
end $$;

create function public.lifecycle_decide(p_actor uuid, p_project uuid, p_decision text, p_reason text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_reason text; v_row public.project_decisions;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  if p_decision is null or p_decision not in ('proceed','pause','pivot','terminate') then
    raise exception 'Zgjidh vendimin.' using errcode = '22023';
  end if;
  v_reason := atomx_okr_private.clean_text(p_reason, 3, 2000, 'Arsyeja');
  insert into public.project_decisions (project_id, decision, reason, decided_by, decided_by_name)
  values (p_project, p_decision, v_reason, p_actor, v_name) returning * into v_row;
  if p_decision in ('pause','terminate') then
    update public.project_phases set status = 'paused', status_reason = v_reason,
      revision = revision + 1, updated_at = now()
    where project_id = p_project and status = 'in_progress';
  end if;
  perform atomx_okr_private.log_event('project', p_project, 'decision_' || p_decision, p_actor,
    v_name, v_reason, '{}'::jsonb);
  return to_jsonb(v_row);
end $$;

revoke all on function public.lifecycle_apply_template(uuid,uuid,uuid) from public, anon, authenticated;
revoke all on function public.lifecycle_add_phase(uuid,uuid,text) from public, anon, authenticated;
revoke all on function public.lifecycle_save_phase(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.lifecycle_set_phase_status(uuid,uuid,integer,text,text) from public, anon, authenticated;
revoke all on function public.lifecycle_add_deliverable(uuid,uuid,text) from public, anon, authenticated;
revoke all on function public.lifecycle_set_deliverable(uuid,uuid,integer,boolean,text,text) from public, anon, authenticated;
revoke all on function public.lifecycle_decide(uuid,uuid,text,text) from public, anon, authenticated;
grant execute on function public.lifecycle_apply_template(uuid,uuid,uuid) to service_role;
grant execute on function public.lifecycle_add_phase(uuid,uuid,text) to service_role;
grant execute on function public.lifecycle_save_phase(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.lifecycle_set_phase_status(uuid,uuid,integer,text,text) to service_role;
grant execute on function public.lifecycle_add_deliverable(uuid,uuid,text) to service_role;
grant execute on function public.lifecycle_set_deliverable(uuid,uuid,integer,boolean,text,text) to service_role;
grant execute on function public.lifecycle_decide(uuid,uuid,text,text) to service_role;

-- ------------------------------------------------------------------ Default templates (reference data)
with t as (
  insert into public.lifecycle_templates (code, project_type, name)
  values ('product_v1', 'internal_saas', 'Cikli i produktit (12 faza)')
  returning id
)
insert into public.lifecycle_template_phases (template_id, position, name, deliverables)
select t.id, p.position, p.name, p.deliverables from t, (values
  (1, 'Ideja dhe vizioni', array['Përkufizimi i problemit','Klientët e synuar','Propozimi i vlerës','Përputhja strategjike','Vizioni i produktit']),
  (2, 'Hulumtimi i tregut', array['Kërkesa e tregut','Analiza e konkurrencës','TAM, SAM dhe SOM','Intervista me klientë','Hulumtimi i çmimeve','Mundësitë e tregut','Burimet dhe datat e hulumtimit']),
  (3, 'Fizibiliteti i biznesit', array['Investimi fillestar','Kostot e zhvillimit','Kostot operative','Modeli i të ardhurave','Strategjia e çmimeve','Skenarët financiarë','Analiza e rreziqeve','Projeksioni i break-even']),
  (4, 'Përkufizimi i produktit', array['Dokumenti i kërkesave të produktit (PRD)','Kërkesat funksionale','Kërkesat jofunksionale','Arkitektura teknike','Kërkesat UX/UI','Backlog-u i produktit','Roadmap-i i zhvillimit']),
  (5, 'Zhvillimi i MVP-së', array['Epics dhe features','Planifikimi i sprinteve','Caktimi i detyrave','Varësitë inxhinierike','Dorëzimet teknike','Konsumi i buxhetit']),
  (6, 'Validimi Alpha dhe Beta', array['Testimi i brendshëm','Klientët pilot','Komentet e përdoruesve','Ndjekja e gabimeve','Eksperimentet e validimit','Kënaqësia e klientëve']),
  (7, 'Gatishmëria për prodhim', array['Testimi i sigurisë','Testimi i performancës','Testimi funksional','Gatishmëria e infrastrukturës','Backup dhe rikuperim','Monitorimi','Dokumentimi','Aprovimi i publikimit']),
  (8, 'Lansimi komercial', array['Gatishmëria e marketingut','Strategjia e shitjes','Çmimet','Onboarding-u i klientëve','Infrastruktura e pagesave','Mbështetja e klientëve','Fushata e lansimit']),
  (9, 'Product-market fit', array['Mbajtja e klientëve','Shkalla e aktivizimit','Analitika e përdorimit','Shkalla e konvertimit','Komentet e klientëve','Gatishmëria për të paguar','Performanca e kohorteve']),
  (10, 'Profitabiliteti', array['Rritja e të ardhurave','Marzhi bruto','Marzhi i kontributit','Shpenzimet operative','Analiza break-even','Rrjedha e parasë','Ekonomia për njësi']),
  (11, 'Shkallëzimi', array['Zgjerimi i ekipit','Shkallëzimi i infrastrukturës','Zgjerimi i marketingut','Automatizimi operativ','Zgjerimi në tregje ndërkombëtare','Partneritetet strategjike']),
  (12, 'Lidershipi në treg', array['Pozicionimi konkurrues','Rritja ndërkombëtare','Partneritetet enterprise','Profitabiliteti afatgjatë','Avantazhi konkurrues i qëndrueshëm'])
) as p(position, name, deliverables);

with t as (
  insert into public.lifecycle_templates (code, project_type, name)
  values ('client_v1', 'client_software', 'Cikli i projektit të klientit (15 hapa)')
  returning id
)
insert into public.lifecycle_template_phases (template_id, position, name, deliverables)
select t.id, p.position, p.name, p.deliverables from t, (values
  (1, 'Lead', array['Kontakti dhe nevoja e klientit']),
  (2, 'Discovery', array['Përmbledhja e discovery']),
  (3, 'Kërkesat', array['Scope-i i dakorduar']),
  (4, 'Vlerësimi i kostos', array['Orët dhe kostoja e vlerësuar']),
  (5, 'Oferta komerciale', array['Oferta e dërguar te klienti']),
  (6, 'Kontrata', array['Kontrata e nënshkruar']),
  (7, 'Planifikimi i projektit', array['Plani dhe ekipi']),
  (8, 'Zhvillimi', array['Versioni i zhvilluar']),
  (9, 'Testimi', array['Raporti i testimit']),
  (10, 'Pranimi nga klienti', array['Aprovimi me shkrim i klientit']),
  (11, 'Vendosja në prodhim', array['Konfirmimi i deploy-it']),
  (12, 'Dorëzimi i dokumentacionit', array['Dokumentacioni i dorëzuar']),
  (13, 'Faturimi', array['Fatura e lëshuar']),
  (14, 'Arkëtimi i pagesës', array['Dëshmia e pagesës']),
  (15, 'Mirëmbajtja dhe mbështetja', array['Marrëveshja e garancisë ose mirëmbajtjes'])
) as p(position, name, deliverables);

notify pgrst, 'reload schema';
commit;
