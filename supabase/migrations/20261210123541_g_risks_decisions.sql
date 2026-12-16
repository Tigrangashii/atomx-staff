begin;
set local lock_timeout = '5s';

-- Phase G: risk register and management decision log. Additive only.
create table public.risks (
  id uuid primary key default gen_random_uuid(),
  category text not null check (category in ('technical','financial','commercial','operational','security','resource')),
  title text not null check (char_length(title) between 3 and 200),
  description text check (char_length(description) <= 4000),
  project_id uuid references public.projects(id) on delete set null,
  owner_id uuid references public.profiles(id) on delete set null,
  probability smallint not null check (probability between 1 and 5),
  impact smallint not null check (impact between 1 and 5),
  mitigation text check (char_length(mitigation) <= 4000),
  review_on date,
  status text not null default 'open' check (status in ('open','mitigating','accepted','closed')),
  status_reason text,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index risks_owner_idx on public.risks(owner_id);
create index risks_project_idx on public.risks(project_id);

create table public.management_decisions (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 3 and 200),
  context text not null check (char_length(context) between 3 and 4000),
  alternatives text check (char_length(alternatives) <= 4000),
  financial_impact numeric(18,2),
  currency text check (currency in ('EUR','CHF','USD')),
  project_id uuid references public.projects(id) on delete set null,
  owner_id uuid references public.profiles(id) on delete set null,
  evidence_url text check (evidence_url is null or (evidence_url like 'https://%' and char_length(evidence_url) <= 500)),
  status text not null default 'proposed' check (status in ('proposed','approved','rejected')),
  decision_note text,
  decided_by uuid references public.profiles(id) on delete set null,
  decided_on date,
  created_by uuid references public.profiles(id) on delete set null,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (financial_impact is null or currency is not null)
);
create index management_decisions_project_idx on public.management_decisions(project_id);
create index management_decisions_owner_idx on public.management_decisions(owner_id);
create index management_decisions_creator_idx on public.management_decisions(created_by);
create index management_decisions_decider_idx on public.management_decisions(decided_by);

alter table public.risks enable row level security;
alter table public.management_decisions enable row level security;
revoke all on public.risks, public.management_decisions from anon, authenticated;
grant select on public.risks, public.management_decisions to authenticated;
grant all on public.risks, public.management_decisions to service_role;
create policy risks_read on public.risks for select to authenticated
  using (atomx_okr_private.is_active_owner()
         or (owner_id = (select auth.uid()) and atomx_okr_private.is_active_staff()));
create policy management_decisions_read on public.management_decisions for select to authenticated
  using (atomx_okr_private.is_active_owner()
         or ((owner_id = (select auth.uid()) or created_by = (select auth.uid())) and atomx_okr_private.is_active_staff()));

-- Director: any risk. Assigned person: updates their own. HR may report a new one.
create function public.gov_save_risk(p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb)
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
  elsif v_actor.role not in ('owner','manager') then
    raise exception 'Rrezikun e regjistron Drejtori ose HR.' using errcode = '42501';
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

-- Accepting or closing a risk needs a reason and is the Director's call.
create function public.gov_set_risk_status(p_actor uuid, p_id uuid, p_expected_revision integer, p_status text, p_reason text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_actor public.profiles; v_old public.risks; v_row public.risks; v_reason text; v_name text;
begin
  select * into v_actor from public.profiles where id = p_actor and is_active for share;
  if not found then raise exception 'Llogaria nuk është aktive.' using errcode = '42501'; end if;
  v_name := coalesce(nullif(btrim(v_actor.full_name), ''), 'Përdoruesi');
  select * into v_old from public.risks where id = p_id for update;
  if not found then raise exception 'Rreziku nuk u gjet.' using errcode = 'P0002'; end if;
  if v_actor.role <> 'owner' and (v_old.owner_id is distinct from p_actor
      or p_status not in ('open','mitigating') or v_old.status in ('accepted','closed')) then
    raise exception 'Pranimin dhe mbylljen e vendos Drejtori.' using errcode = '42501';
  end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Rreziku është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if p_status is null or p_status = v_old.status or p_status not in ('open','mitigating','accepted','closed') then
    raise exception 'Ky ndryshim nuk lejohet.' using errcode = '22023';
  end if;
  v_reason := atomx_okr_private.clean_text(p_reason, 0, 1000, 'Arsyeja');
  if v_reason is null and (p_status in ('accepted','closed') or v_old.status in ('accepted','closed')) then
    raise exception 'Shkruaj arsyen.' using errcode = '22023';
  end if;
  update public.risks set status = p_status, status_reason = v_reason, revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_row;
  perform atomx_okr_private.log_event('risk', p_id, 'status_' || p_status, p_actor, v_name, v_reason,
    jsonb_build_object('from', v_old.status));
  return to_jsonb(v_row);
end $$;

-- Director or HR propose; only a proposal can be edited.
create function public.gov_save_decision(p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_actor public.profiles; v_old public.management_decisions; v_row public.management_decisions; v_name text;
        v_impact numeric := (p_data->>'financial_impact')::numeric;
        v_url text := nullif(btrim(p_data->>'evidence_url'), '');
begin
  select * into v_actor from public.profiles where id = p_actor and is_active for share;
  if not found or v_actor.role not in ('owner','manager') then
    raise exception 'Vendimet i propozon Drejtori ose HR.' using errcode = '42501';
  end if;
  v_name := coalesce(nullif(btrim(v_actor.full_name), ''), 'Përdoruesi');
  if v_url is not null and v_url not like 'https://%' then
    raise exception 'Lidhja duhet të fillojë me https://' using errcode = '22023';
  end if;
  if p_id is null then
    insert into public.management_decisions (title, context, alternatives, financial_impact, currency,
      project_id, owner_id, evidence_url, created_by)
    values (atomx_okr_private.clean_text(p_data->>'title', 3, 200, 'Vendimi'),
      atomx_okr_private.clean_text(p_data->>'context', 3, 4000, 'Konteksti'),
      atomx_okr_private.clean_text(p_data->>'alternatives', 0, 4000, 'Alternativat'),
      v_impact, case when v_impact is not null then p_data->>'currency' end,
      (p_data->>'project_id')::uuid, (p_data->>'owner_id')::uuid, v_url, p_actor)
    returning * into v_row;
    insert into public.notifications (user_id, title, message)
    select id, 'Vendim për aprovim', v_row.title from public.profiles
    where role = 'owner' and is_active and id <> p_actor;
  else
    select * into v_old from public.management_decisions where id = p_id for update;
    if not found then raise exception 'Vendimi nuk u gjet.' using errcode = 'P0002'; end if;
    if v_actor.role <> 'owner' and v_old.created_by is distinct from p_actor then
      raise exception 'Vetëm autori ose Drejtori.' using errcode = '42501';
    end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Vendimi është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
    end if;
    if v_old.status <> 'proposed' then
      raise exception 'Vendimi i marrë nuk ndryshohet. Regjistro një vendim të ri.' using errcode = '22023';
    end if;
    update public.management_decisions set
      title = atomx_okr_private.clean_text(p_data->>'title', 3, 200, 'Vendimi'),
      context = atomx_okr_private.clean_text(p_data->>'context', 3, 4000, 'Konteksti'),
      alternatives = atomx_okr_private.clean_text(p_data->>'alternatives', 0, 4000, 'Alternativat'),
      financial_impact = v_impact, currency = case when v_impact is not null then p_data->>'currency' end,
      project_id = (p_data->>'project_id')::uuid, owner_id = (p_data->>'owner_id')::uuid, evidence_url = v_url,
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
  end if;
  perform atomx_okr_private.log_event('decision', v_row.id, case when p_id is null then 'proposed' else 'updated' end,
    p_actor, v_name, null, '{}');
  return to_jsonb(v_row);
end $$;

create function public.gov_decide(p_actor uuid, p_id uuid, p_expected_revision integer, p_status text, p_note text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.management_decisions; v_row public.management_decisions; v_note text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_old from public.management_decisions where id = p_id for update;
  if not found then raise exception 'Vendimi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_old.revision <> p_expected_revision or v_old.status <> 'proposed' then
    raise exception 'Vendimi është marrë ose ndryshuar. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if p_status is null or p_status not in ('approved','rejected') then
    raise exception 'Zgjidh aprovo ose refuzo.' using errcode = '22023';
  end if;
  v_note := atomx_okr_private.clean_text(p_note, 0, 2000, 'Shënimi');
  if p_status = 'rejected' and v_note is null then
    raise exception 'Shkruaj pse refuzohet.' using errcode = '22023';
  end if;
  update public.management_decisions set status = p_status, decision_note = v_note, decided_by = p_actor,
    decided_on = (now() at time zone 'Europe/Budapest')::date, revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_row;
  if v_old.created_by is not null and v_old.created_by <> p_actor then
    insert into public.notifications (user_id, title, message)
    values (v_old.created_by, case when p_status = 'approved' then 'Vendimi u aprovua' else 'Vendimi u refuzua' end, v_row.title);
  end if;
  perform atomx_okr_private.log_event('decision', p_id, p_status, p_actor, v_name, v_note, '{}');
  return to_jsonb(v_row);
end $$;

revoke all on function public.gov_save_risk(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.gov_set_risk_status(uuid,uuid,integer,text,text) from public, anon, authenticated;
revoke all on function public.gov_save_decision(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.gov_decide(uuid,uuid,integer,text,text) from public, anon, authenticated;
grant execute on function public.gov_save_risk(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.gov_set_risk_status(uuid,uuid,integer,text,text) to service_role;
grant execute on function public.gov_save_decision(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.gov_decide(uuid,uuid,integer,text,text) to service_role;

notify pgrst, 'reload schema';
commit;
