begin;
set local lock_timeout = '5s';

-- Phase F: markets, plans, campaigns, leads, customers and subscriptions. Additive only.
-- The Director manages everything; a person assigned to a lead sees and works that lead.
create table public.crm_markets (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  created_at timestamptz not null default now()
);
create unique index crm_markets_name_unique on public.crm_markets (lower(name));

create table public.crm_plans (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete restrict,
  market_id uuid references public.crm_markets(id) on delete restrict,
  name text not null check (char_length(name) between 2 and 80),
  price_monthly numeric(18,2) not null check (price_monthly > 0),
  currency text not null check (currency in ('EUR','CHF','USD')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create index crm_plans_project_idx on public.crm_plans(project_id);
create index crm_plans_market_idx on public.crm_plans(market_id);

create table public.crm_campaigns (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 120),
  project_id uuid references public.projects(id) on delete set null,
  market_id uuid references public.crm_markets(id) on delete restrict,
  channel text not null check (channel in ('social','search','event','email','referral','other')),
  starts_on date not null,
  ends_on date,
  spend numeric(18,2) check (spend >= 0),
  currency text not null check (currency in ('EUR','CHF','USD')),
  created_at timestamptz not null default now(),
  check (ends_on is null or ends_on >= starts_on)
);
create index crm_campaigns_project_idx on public.crm_campaigns(project_id);
create index crm_campaigns_market_idx on public.crm_campaigns(market_id);

create table public.crm_leads (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 160),
  contact_name text check (char_length(contact_name) <= 160),
  email text check (char_length(email) <= 200),
  phone text check (char_length(phone) <= 60),
  project_id uuid references public.projects(id) on delete set null,
  market_id uuid references public.crm_markets(id) on delete restrict,
  campaign_id uuid references public.crm_campaigns(id) on delete set null,
  owner_id uuid references public.profiles(id) on delete set null,
  stage text not null default 'new' check (stage in ('new','contacted','demo','proposal','won','lost')),
  value_monthly numeric(18,2) check (value_monthly >= 0),
  currency text not null default 'EUR' check (currency in ('EUR','CHF','USD')),
  next_step text check (char_length(next_step) <= 500),
  next_step_on date,
  lost_reason text,
  closed_on date,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index crm_leads_owner_idx on public.crm_leads(owner_id);
create index crm_leads_project_idx on public.crm_leads(project_id);
create index crm_leads_market_idx on public.crm_leads(market_id);
create index crm_leads_campaign_idx on public.crm_leads(campaign_id);

create table public.crm_customers (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 160),
  lead_id uuid unique references public.crm_leads(id) on delete set null,
  market_id uuid references public.crm_markets(id) on delete restrict,
  campaign_id uuid references public.crm_campaigns(id) on delete set null,
  since date not null,
  created_at timestamptz not null default now()
);
create index crm_customers_market_idx on public.crm_customers(market_id);
create index crm_customers_campaign_idx on public.crm_customers(campaign_id);

create table public.crm_subscriptions (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.crm_customers(id) on delete cascade,
  plan_id uuid not null references public.crm_plans(id) on delete restrict,
  -- price agreed at signup; later plan changes do not rewrite history
  price_monthly numeric(18,2) not null check (price_monthly > 0),
  currency text not null check (currency in ('EUR','CHF','USD')),
  started_on date not null,
  ended_on date,
  end_reason text,
  created_at timestamptz not null default now(),
  check (ended_on is null or ended_on >= started_on)
);
create index crm_subscriptions_customer_idx on public.crm_subscriptions(customer_id);
create index crm_subscriptions_plan_idx on public.crm_subscriptions(plan_id);

alter table public.crm_markets enable row level security;
alter table public.crm_plans enable row level security;
alter table public.crm_campaigns enable row level security;
alter table public.crm_leads enable row level security;
alter table public.crm_customers enable row level security;
alter table public.crm_subscriptions enable row level security;
revoke all on public.crm_markets, public.crm_plans, public.crm_campaigns, public.crm_leads,
  public.crm_customers, public.crm_subscriptions from anon, authenticated;
grant select on public.crm_markets, public.crm_plans, public.crm_campaigns, public.crm_leads,
  public.crm_customers, public.crm_subscriptions to authenticated;
grant all on public.crm_markets, public.crm_plans, public.crm_campaigns, public.crm_leads,
  public.crm_customers, public.crm_subscriptions to service_role;
create policy crm_markets_read on public.crm_markets for select to authenticated
  using (atomx_okr_private.is_active_staff());
create policy crm_plans_read on public.crm_plans for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy crm_campaigns_read on public.crm_campaigns for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy crm_leads_read on public.crm_leads for select to authenticated
  using (atomx_okr_private.is_active_owner()
         or (owner_id = (select auth.uid()) and atomx_okr_private.is_active_staff()));
create policy crm_customers_read on public.crm_customers for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy crm_subscriptions_read on public.crm_subscriptions for select to authenticated
  using (atomx_okr_private.is_active_owner());

create function public.crm_save_market(p_actor uuid, p_name text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_title text; v_row public.crm_markets;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  v_title := atomx_okr_private.clean_text(p_name, 2, 80, 'Emri i tregut');
  if exists (select 1 from public.crm_markets where lower(name) = lower(v_title)) then
    raise exception 'Ky treg ekziston.' using errcode = 'PT409';
  end if;
  insert into public.crm_markets (name) values (v_title) returning * into v_row;
  perform atomx_okr_private.log_event('crm_market', v_row.id, 'created', p_actor, v_name, null, '{}');
  return to_jsonb(v_row);
end $$;

create function public.crm_save_plan(p_actor uuid, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.crm_plans; v_price numeric := (p_data->>'price_monthly')::numeric;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if (p_data->>'project_id') is null then raise exception 'Zgjidh produktin.' using errcode = '22023'; end if;
  if v_price is null or v_price <= 0 then raise exception 'Çmimi duhet të jetë pozitiv.' using errcode = '22023'; end if;
  insert into public.crm_plans (project_id, market_id, name, price_monthly, currency)
  values ((p_data->>'project_id')::uuid, (p_data->>'market_id')::uuid,
    atomx_okr_private.clean_text(p_data->>'name', 2, 80, 'Emri i planit'), v_price, p_data->>'currency')
  returning * into v_row;
  perform atomx_okr_private.log_event('crm_plan', v_row.id, 'created', p_actor, v_name, null, to_jsonb(v_row));
  return to_jsonb(v_row);
end $$;

create function public.crm_save_campaign(p_actor uuid, p_id uuid, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.crm_campaigns;
        v_start date := (p_data->>'starts_on')::date; v_end date := (p_data->>'ends_on')::date;
        v_spend numeric := (p_data->>'spend')::numeric;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if v_start is null or v_end < v_start then raise exception 'Kontrollo datat e fushatës.' using errcode = '22023'; end if;
  if v_spend < 0 then raise exception 'Shpenzimi nuk mund të jetë negativ.' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.crm_campaigns (name, project_id, market_id, channel, starts_on, ends_on, spend, currency)
    values (atomx_okr_private.clean_text(p_data->>'name', 2, 120, 'Emri i fushatës'),
      (p_data->>'project_id')::uuid, (p_data->>'market_id')::uuid, p_data->>'channel', v_start, v_end, v_spend, p_data->>'currency')
    returning * into v_row;
  else
    update public.crm_campaigns set name = atomx_okr_private.clean_text(p_data->>'name', 2, 120, 'Emri i fushatës'),
      project_id = (p_data->>'project_id')::uuid, market_id = (p_data->>'market_id')::uuid, channel = p_data->>'channel',
      starts_on = v_start, ends_on = v_end, spend = v_spend, currency = p_data->>'currency'
    where id = p_id returning * into v_row;
    if not found then raise exception 'Fushata nuk u gjet.' using errcode = 'P0002'; end if;
  end if;
  perform atomx_okr_private.log_event('crm_campaign', v_row.id, case when p_id is null then 'created' else 'updated' end,
    p_actor, v_name, null, to_jsonb(v_row));
  return to_jsonb(v_row);
end $$;

-- Director: any lead. Assigned person: only their own, and cannot hand it to someone else.
create function public.crm_save_lead(p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_actor public.profiles; v_old public.crm_leads; v_row public.crm_leads; v_name text;
        v_owner uuid := (p_data->>'owner_id')::uuid; v_value numeric := (p_data->>'value_monthly')::numeric;
begin
  select * into v_actor from public.profiles where id = p_actor and is_active for share;
  if not found then raise exception 'Llogaria nuk është aktive.' using errcode = '42501'; end if;
  v_name := coalesce(nullif(btrim(v_actor.full_name), ''), 'Përdoruesi');
  if p_id is not null then
    select * into v_old from public.crm_leads where id = p_id for update;
    if not found then raise exception 'Kontakti nuk u gjet.' using errcode = 'P0002'; end if;
  end if;
  if v_actor.role <> 'owner' then
    if p_id is null or v_old.owner_id is distinct from p_actor then
      raise exception 'Vetëm Drejtori ose përgjegjësi i kontaktit.' using errcode = '42501';
    end if;
    v_owner := v_old.owner_id;
  end if;
  if p_id is not null and v_old.revision <> p_expected_revision then
    raise exception 'Kontakti është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if v_owner is not null and not exists (select 1 from public.profiles where id = v_owner and is_active) then
    raise exception 'Përgjegjësi nuk është aktiv.' using errcode = '22023';
  end if;
  if v_value < 0 then raise exception 'Vlera nuk mund të jetë negative.' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.crm_leads (name, contact_name, email, phone, project_id, market_id, campaign_id, owner_id,
      value_monthly, currency, next_step, next_step_on)
    values (atomx_okr_private.clean_text(p_data->>'name', 2, 160, 'Emri'),
      atomx_okr_private.clean_text(p_data->>'contact_name', 0, 160, 'Kontakti'),
      atomx_okr_private.clean_text(p_data->>'email', 0, 200, 'Email'),
      atomx_okr_private.clean_text(p_data->>'phone', 0, 60, 'Telefoni'),
      (p_data->>'project_id')::uuid, (p_data->>'market_id')::uuid, (p_data->>'campaign_id')::uuid, v_owner,
      v_value, coalesce(p_data->>'currency','EUR'),
      atomx_okr_private.clean_text(p_data->>'next_step', 0, 500, 'Hapi i radhës'), (p_data->>'next_step_on')::date)
    returning * into v_row;
  else
    update public.crm_leads set name = atomx_okr_private.clean_text(p_data->>'name', 2, 160, 'Emri'),
      contact_name = atomx_okr_private.clean_text(p_data->>'contact_name', 0, 160, 'Kontakti'),
      email = atomx_okr_private.clean_text(p_data->>'email', 0, 200, 'Email'),
      phone = atomx_okr_private.clean_text(p_data->>'phone', 0, 60, 'Telefoni'),
      project_id = (p_data->>'project_id')::uuid, market_id = (p_data->>'market_id')::uuid,
      campaign_id = (p_data->>'campaign_id')::uuid, owner_id = v_owner, value_monthly = v_value,
      currency = coalesce(p_data->>'currency','EUR'),
      next_step = atomx_okr_private.clean_text(p_data->>'next_step', 0, 500, 'Hapi i radhës'),
      next_step_on = (p_data->>'next_step_on')::date, revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
  end if;
  if v_owner is not null and v_owner <> p_actor and v_owner is distinct from v_old.owner_id then
    insert into public.notifications (user_id, title, message)
    values (v_owner, 'Kontakt i ri shitjeje', format('%s të caktoi: %s', v_name, v_row.name));
  end if;
  perform atomx_okr_private.log_event('crm_lead', v_row.id, case when p_id is null then 'created' else 'updated' end,
    p_actor, v_name, null, '{}');
  return to_jsonb(v_row);
end $$;

-- Winning a lead creates the customer. A won lead is final.
create function public.crm_set_lead_stage(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_stage text, p_reason text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_actor public.profiles; v_old public.crm_leads; v_row public.crm_leads; v_reason text; v_name text;
        v_today date := (now() at time zone 'Europe/Budapest')::date;
begin
  select * into v_actor from public.profiles where id = p_actor and is_active for share;
  if not found then raise exception 'Llogaria nuk është aktive.' using errcode = '42501'; end if;
  v_name := coalesce(nullif(btrim(v_actor.full_name), ''), 'Përdoruesi');
  select * into v_old from public.crm_leads where id = p_id for update;
  if not found then raise exception 'Kontakti nuk u gjet.' using errcode = 'P0002'; end if;
  if v_actor.role <> 'owner' and v_old.owner_id is distinct from p_actor then
    raise exception 'Vetëm Drejtori ose përgjegjësi i kontaktit.' using errcode = '42501';
  end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Kontakti është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if v_old.stage = 'won' then raise exception 'Kontakti i fituar është tashmë klient.' using errcode = '22023'; end if;
  if p_stage is null or p_stage = v_old.stage or p_stage not in ('new','contacted','demo','proposal','won','lost') then
    raise exception 'Ky ndryshim nuk lejohet.' using errcode = '22023';
  end if;
  v_reason := atomx_okr_private.clean_text(p_reason, 0, 1000, 'Arsyeja');
  if p_stage = 'lost' and v_reason is null then
    raise exception 'Shkruaj pse u humb.' using errcode = '22023';
  end if;
  update public.crm_leads set stage = p_stage,
    lost_reason = case when p_stage = 'lost' then v_reason end,
    closed_on = case when p_stage in ('won','lost') then v_today end,
    revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_row;
  if p_stage = 'won' then
    insert into public.crm_customers (name, lead_id, market_id, campaign_id, since)
    values (v_row.name, v_row.id, v_row.market_id, v_row.campaign_id, v_today);
    insert into public.notifications (user_id, title, message)
    select id, 'Klient i ri', format('%s fitoi klientin %s.', v_name, v_row.name)
    from public.profiles where role = 'owner' and is_active and id <> p_actor;
  end if;
  perform atomx_okr_private.log_event('crm_lead', p_id, 'stage_' || p_stage, p_actor, v_name, v_reason,
    jsonb_build_object('from', v_old.stage));
  return to_jsonb(v_row);
end $$;

create function public.crm_start_subscription(p_actor uuid, p_customer uuid, p_plan uuid, p_started date)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_plan public.crm_plans; v_row public.crm_subscriptions;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.crm_customers where id = p_customer for update;
  if not found then raise exception 'Klienti nuk u gjet.' using errcode = 'P0002'; end if;
  select * into v_plan from public.crm_plans where id = p_plan and active;
  if not found then raise exception 'Plani nuk u gjet.' using errcode = 'P0002'; end if;
  if p_started is null then raise exception 'Vendos datën e fillimit.' using errcode = '22023'; end if;
  if exists (select 1 from public.crm_subscriptions s join public.crm_plans pl on pl.id = s.plan_id
             where s.customer_id = p_customer and pl.project_id = v_plan.project_id
               and (s.ended_on is null or s.ended_on > p_started)) then
    raise exception 'Ky klient ka tashmë abonim aktiv për këtë produkt.' using errcode = 'PT409';
  end if;
  insert into public.crm_subscriptions (customer_id, plan_id, price_monthly, currency, started_on)
  values (p_customer, p_plan, v_plan.price_monthly, v_plan.currency, p_started) returning * into v_row;
  perform atomx_okr_private.log_event('crm_customer', p_customer, 'subscribed', p_actor, v_name, null, to_jsonb(v_row));
  return to_jsonb(v_row);
end $$;

create function public.crm_end_subscription(p_actor uuid, p_id uuid, p_ended date, p_reason text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.crm_subscriptions; v_row public.crm_subscriptions; v_reason text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_old from public.crm_subscriptions where id = p_id for update;
  if not found then raise exception 'Abonimi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_old.ended_on is not null then raise exception 'Abonimi është mbyllur tashmë.' using errcode = 'PT409'; end if;
  if p_ended is null or p_ended < v_old.started_on then raise exception 'Kontrollo datën e mbylljes.' using errcode = '22023'; end if;
  v_reason := atomx_okr_private.clean_text(p_reason, 3, 1000, 'Arsyeja');
  update public.crm_subscriptions set ended_on = p_ended, end_reason = v_reason where id = p_id returning * into v_row;
  perform atomx_okr_private.log_event('crm_customer', v_old.customer_id, 'unsubscribed', p_actor, v_name, v_reason, to_jsonb(v_row));
  return to_jsonb(v_row);
end $$;

revoke all on function public.crm_save_market(uuid,text) from public, anon, authenticated;
revoke all on function public.crm_save_plan(uuid,jsonb) from public, anon, authenticated;
revoke all on function public.crm_save_campaign(uuid,uuid,jsonb) from public, anon, authenticated;
revoke all on function public.crm_save_lead(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.crm_set_lead_stage(uuid,uuid,integer,text,text) from public, anon, authenticated;
revoke all on function public.crm_start_subscription(uuid,uuid,uuid,date) from public, anon, authenticated;
revoke all on function public.crm_end_subscription(uuid,uuid,date,text) from public, anon, authenticated;
grant execute on function public.crm_save_market(uuid,text) to service_role;
grant execute on function public.crm_save_plan(uuid,jsonb) to service_role;
grant execute on function public.crm_save_campaign(uuid,uuid,jsonb) to service_role;
grant execute on function public.crm_save_lead(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.crm_set_lead_stage(uuid,uuid,integer,text,text) to service_role;
grant execute on function public.crm_start_subscription(uuid,uuid,uuid,date) to service_role;
grant execute on function public.crm_end_subscription(uuid,uuid,date,text) to service_role;

notify pgrst, 'reload schema';
commit;
