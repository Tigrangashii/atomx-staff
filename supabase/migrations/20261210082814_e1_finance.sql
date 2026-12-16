begin;
set local lock_timeout = '5s';

-- Phase E1: management finance (not statutory accounting). Director only.
-- One row per transaction that moves through stages, so nothing is counted twice.
create table public.finance_entries (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('cost','revenue')),
  category text not null,
  stage text not null check (stage in ('planned','committed','accrued','invoiced','paid','void')),
  amount numeric(18,2) not null check (amount > 0),
  currency text not null check (currency in ('EUR','CHF','USD')),
  entry_date date not null,
  due_date date,
  paid_on date,
  project_id uuid references public.projects(id) on delete restrict,
  description text not null check (char_length(description) between 2 and 500),
  counterparty text check (char_length(counterparty) <= 200),
  invoice_number text check (char_length(invoice_number) <= 80),
  created_by uuid references public.profiles(id) on delete set null,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (kind = 'cost' and category in ('salaries','employer_contributions','infrastructure','ai_api','software',
      'contractor','payment_fees','marketing','sales','administration','other_cost'))
    or (kind = 'revenue' and category in ('subscription','project','other_revenue'))),
  check ((stage = 'paid') = (paid_on is not null))
);
create index finance_entries_date_idx on public.finance_entries(entry_date);
create index finance_entries_project_idx on public.finance_entries(project_id);
create index finance_entries_paid_idx on public.finance_entries(paid_on);
create index finance_entries_creator_idx on public.finance_entries(created_by);

-- Shared company cost split between projects; the remainder stays with the company.
create table public.finance_allocations (
  entry_id uuid not null references public.finance_entries(id) on delete cascade,
  project_id uuid not null references public.projects(id) on delete restrict,
  percent numeric(5,2) not null check (percent > 0 and percent <= 100),
  primary key (entry_id, project_id)
);
create index finance_allocations_project_idx on public.finance_allocations(project_id);

-- Historical rates: how many EUR one unit was worth on a date.
create table public.fx_rates (
  currency text not null check (currency in ('CHF','USD')),
  rate_date date not null,
  eur_per_unit numeric(18,8) not null check (eur_per_unit > 0),
  created_by uuid references public.profiles(id) on delete set null,
  primary key (currency, rate_date)
);
create index fx_rates_creator_idx on public.fx_rates(created_by);

create table public.finance_budgets (
  id uuid primary key default gen_random_uuid(),
  year integer not null check (year between 2000 and 2100),
  project_id uuid references public.projects(id) on delete cascade,
  amount numeric(18,2) not null check (amount >= 0),
  currency text not null check (currency in ('EUR','CHF','USD')),
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  unique nulls not distinct (year, project_id)
);
create index finance_budgets_project_idx on public.finance_budgets(project_id);
create index finance_budgets_actor_idx on public.finance_budgets(updated_by);

-- Bank balance as entered by the Director; needed for cash runway.
create table public.finance_cash_balances (
  as_of date primary key,
  amount numeric(18,2) not null,
  currency text not null check (currency in ('EUR','CHF','USD')),
  created_by uuid references public.profiles(id) on delete set null
);
create index finance_cash_balances_creator_idx on public.finance_cash_balances(created_by);

alter table public.finance_entries enable row level security;
alter table public.finance_allocations enable row level security;
alter table public.fx_rates enable row level security;
alter table public.finance_budgets enable row level security;
alter table public.finance_cash_balances enable row level security;
revoke all on public.finance_entries, public.finance_allocations, public.fx_rates,
  public.finance_budgets, public.finance_cash_balances from anon, authenticated;
grant select on public.finance_entries, public.finance_allocations, public.fx_rates,
  public.finance_budgets, public.finance_cash_balances to authenticated;
grant all on public.finance_entries, public.finance_allocations, public.fx_rates,
  public.finance_budgets, public.finance_cash_balances to service_role;
create policy finance_entries_read on public.finance_entries for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy finance_allocations_read on public.finance_allocations for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy fx_rates_read on public.fx_rates for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy finance_budgets_read on public.finance_budgets for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy finance_cash_balances_read on public.finance_cash_balances for select to authenticated
  using (atomx_okr_private.is_active_owner());

create function public.finance_save_entry(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb, p_reason text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.finance_entries; v_row public.finance_entries; v_reason text;
        v_amount numeric := (p_data->>'amount')::numeric;
        v_date date := (p_data->>'entry_date')::date;
        v_project uuid := (p_data->>'project_id')::uuid;
        v_stage text := p_data->>'stage';
        v_paid date := (p_data->>'paid_on')::date;
        v_alloc jsonb := coalesce(p_data->'allocations', '[]'::jsonb);
        v_total numeric;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  v_reason := atomx_okr_private.clean_text(p_reason, 0, 1000, 'Arsyeja');
  if v_amount is null or v_amount <= 0 or v_amount <> round(v_amount, 2) then
    raise exception 'Shuma duhet të jetë pozitive me deri 2 shifra dhjetore.' using errcode = '22023';
  end if;
  if v_date is null then raise exception 'Vendos datën.' using errcode = '22023'; end if;
  if v_project is not null and not exists (select 1 from public.projects where id = v_project) then
    raise exception 'Projekti nuk u gjet.' using errcode = 'P0002';
  end if;
  select coalesce(sum((a->>'percent')::numeric), 0) into v_total from jsonb_array_elements(v_alloc) a;
  if jsonb_array_length(v_alloc) > 0 then
    if v_project is not null or p_data->>'kind' <> 'cost' then
      raise exception 'Ndahen vetëm kostot e përbashkëta (pa projekt të vetëm).' using errcode = '22023';
    end if;
    if v_total > 100 or exists (select 1 from jsonb_array_elements(v_alloc) a where coalesce((a->>'percent')::numeric, 0) <= 0) then
      raise exception 'Ndarja nuk mund të kalojë 100%% dhe çdo pjesë duhet të jetë pozitive.' using errcode = '22023';
    end if;
  end if;

  if p_id is null then
    if v_stage is null or v_stage not in ('planned','committed','accrued','invoiced','paid') then
      raise exception 'Zgjidh fazën.' using errcode = '22023';
    end if;
    if v_stage = 'paid' and v_paid is null then
      raise exception 'Vendos datën e pagesës.' using errcode = '22023';
    end if;
    insert into public.finance_entries (kind, category, stage, amount, currency, entry_date, due_date, paid_on,
      project_id, description, counterparty, invoice_number, created_by)
    values (p_data->>'kind', p_data->>'category', v_stage, v_amount, p_data->>'currency', v_date,
      (p_data->>'due_date')::date, case when v_stage = 'paid' then v_paid end, v_project,
      atomx_okr_private.clean_text(p_data->>'description', 2, 500, 'Përshkrimi'),
      atomx_okr_private.clean_text(p_data->>'counterparty', 0, 200, 'Pala'),
      atomx_okr_private.clean_text(p_data->>'invoice_number', 0, 80, 'Numri i faturës'), p_actor)
    returning * into v_row;
  else
    select * into v_old from public.finance_entries where id = p_id for update;
    if not found then raise exception 'Transaksioni nuk u gjet.' using errcode = 'P0002'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Transaksioni është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
    end if;
    if v_old.stage = 'void' then raise exception 'Transaksioni i anuluar nuk ndryshohet.' using errcode = '22023'; end if;
    if v_old.stage in ('invoiced','paid') and v_reason is null and (
         v_old.amount <> v_amount or v_old.currency <> p_data->>'currency' or v_old.entry_date <> v_date) then
      raise exception 'Shuma ose data e një fature kërkon arsye për ndryshim.' using errcode = '22023';
    end if;
    update public.finance_entries set kind = p_data->>'kind', category = p_data->>'category',
      amount = v_amount, currency = p_data->>'currency', entry_date = v_date,
      due_date = (p_data->>'due_date')::date, project_id = v_project,
      description = atomx_okr_private.clean_text(p_data->>'description', 2, 500, 'Përshkrimi'),
      counterparty = atomx_okr_private.clean_text(p_data->>'counterparty', 0, 200, 'Pala'),
      invoice_number = atomx_okr_private.clean_text(p_data->>'invoice_number', 0, 80, 'Numri i faturës'),
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
    delete from public.finance_allocations where entry_id = p_id;
  end if;
  insert into public.finance_allocations (entry_id, project_id, percent)
  select v_row.id, (a->>'project_id')::uuid, (a->>'percent')::numeric from jsonb_array_elements(v_alloc) a;

  perform atomx_okr_private.log_event('finance_entry', v_row.id,
    case when p_id is null then 'created' else 'updated' end, p_actor, v_name, v_reason,
    jsonb_build_object('before', case when p_id is null then null else to_jsonb(v_old) end, 'after', to_jsonb(v_row), 'allocations', v_alloc));
  return to_jsonb(v_row);
end $$;

-- Forward through the stages freely; going back or voiding needs a reason.
create function public.finance_set_stage(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_stage text, p_paid_on date, p_reason text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.finance_entries; v_row public.finance_entries; v_reason text;
        v_order text[] := array['planned','committed','accrued','invoiced','paid'];
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_old from public.finance_entries where id = p_id for update;
  if not found then raise exception 'Transaksioni nuk u gjet.' using errcode = 'P0002'; end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Transaksioni është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if v_old.stage = 'void' or p_stage is null or p_stage = v_old.stage
     or (p_stage <> 'void' and not (p_stage = any(v_order))) then
    raise exception 'Ky ndryshim faze nuk lejohet.' using errcode = '22023';
  end if;
  v_reason := atomx_okr_private.clean_text(p_reason, 0, 1000, 'Arsyeja');
  if v_reason is null and (p_stage = 'void' or array_position(v_order, p_stage) < array_position(v_order, v_old.stage)) then
    raise exception 'Shkruaj arsyen e këtij ndryshimi.' using errcode = '22023';
  end if;
  if p_stage = 'paid' then
    if p_paid_on is null then raise exception 'Vendos datën e pagesës.' using errcode = '22023'; end if;
    if p_paid_on > (now() at time zone 'Europe/Budapest')::date then
      raise exception 'Data e pagesës nuk mund të jetë në të ardhmen.' using errcode = '22023';
    end if;
  end if;
  update public.finance_entries set stage = p_stage, paid_on = case when p_stage = 'paid' then p_paid_on end,
    revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_row;
  perform atomx_okr_private.log_event('finance_entry', p_id, 'stage_' || p_stage, p_actor, v_name, v_reason,
    jsonb_build_object('from', v_old.stage, 'paid_on', v_row.paid_on));
  return to_jsonb(v_row);
end $$;

create function public.finance_save_rate(p_actor uuid, p_currency text, p_date date, p_rate numeric)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if p_currency is null or p_currency not in ('CHF','USD') or p_date is null or p_rate is null or p_rate <= 0 then
    raise exception 'Vendos monedhën, datën dhe kursin pozitiv.' using errcode = '22023';
  end if;
  insert into public.fx_rates (currency, rate_date, eur_per_unit, created_by)
  values (p_currency, p_date, p_rate, p_actor)
  on conflict (currency, rate_date) do update set eur_per_unit = excluded.eur_per_unit, created_by = p_actor;
  perform atomx_okr_private.log_event('fx_rate', gen_random_uuid(), 'saved', p_actor, v_name, null,
    jsonb_build_object('currency', p_currency, 'date', p_date, 'rate', p_rate));
  return jsonb_build_object('ok', true);
end $$;

-- p_amount null removes the budget (unknown again, not zero).
create function public.finance_save_budget(
  p_actor uuid, p_year integer, p_project uuid, p_amount numeric, p_currency text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if p_year is null or p_year < 2000 or p_year > 2100 then raise exception 'Viti nuk është i vlefshëm.' using errcode = '22023'; end if;
  if p_amount is null then
    delete from public.finance_budgets where year = p_year and project_id is not distinct from p_project;
  else
    if p_amount < 0 or p_currency is null or p_currency not in ('EUR','CHF','USD') then
      raise exception 'Buxheti dhe monedha nuk janë të vlefshme.' using errcode = '22023';
    end if;
    insert into public.finance_budgets (year, project_id, amount, currency, updated_by)
    values (p_year, p_project, p_amount, p_currency, p_actor)
    on conflict (year, project_id) do update set amount = excluded.amount, currency = excluded.currency,
      updated_by = p_actor, updated_at = now();
  end if;
  perform atomx_okr_private.log_event('finance_budget', coalesce(p_project, gen_random_uuid()), 'saved', p_actor, v_name, null,
    jsonb_build_object('year', p_year, 'project_id', p_project, 'amount', p_amount, 'currency', p_currency));
  return jsonb_build_object('ok', true);
end $$;

create function public.finance_save_balance(p_actor uuid, p_date date, p_amount numeric, p_currency text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if p_date is null or p_amount is null or p_currency is null or p_currency not in ('EUR','CHF','USD') then
    raise exception 'Vendos datën, shumën dhe monedhën.' using errcode = '22023';
  end if;
  if p_date > (now() at time zone 'Europe/Budapest')::date then
    raise exception 'Gjendja e llogarisë nuk mund të jetë në të ardhmen.' using errcode = '22023';
  end if;
  insert into public.finance_cash_balances (as_of, amount, currency, created_by)
  values (p_date, p_amount, p_currency, p_actor)
  on conflict (as_of) do update set amount = excluded.amount, currency = excluded.currency, created_by = p_actor;
  perform atomx_okr_private.log_event('cash_balance', gen_random_uuid(), 'saved', p_actor, v_name, null,
    jsonb_build_object('as_of', p_date, 'amount', p_amount, 'currency', p_currency));
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.finance_save_entry(uuid,uuid,integer,jsonb,text) from public, anon, authenticated;
revoke all on function public.finance_set_stage(uuid,uuid,integer,text,date,text) from public, anon, authenticated;
revoke all on function public.finance_save_rate(uuid,text,date,numeric) from public, anon, authenticated;
revoke all on function public.finance_save_budget(uuid,integer,uuid,numeric,text) from public, anon, authenticated;
revoke all on function public.finance_save_balance(uuid,date,numeric,text) from public, anon, authenticated;
grant execute on function public.finance_save_entry(uuid,uuid,integer,jsonb,text) to service_role;
grant execute on function public.finance_set_stage(uuid,uuid,integer,text,date,text) to service_role;
grant execute on function public.finance_save_rate(uuid,text,date,numeric) to service_role;
grant execute on function public.finance_save_budget(uuid,integer,uuid,numeric,text) to service_role;
grant execute on function public.finance_save_balance(uuid,date,numeric,text) to service_role;

notify pgrst, 'reload schema';
commit;
