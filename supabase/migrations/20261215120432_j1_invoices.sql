begin;
set local lock_timeout = '5s';

-- Invoices created for projects. Director only, like all finance.
-- A draft has no number; issuing gives the next number of the year, records the
-- issuer details as they are today, and adds the invoice to the finance ledger.

-- Who issues the invoices (one row).
create table public.invoice_settings (
  id integer primary key default 1 check (id = 1),
  legal_name text check (char_length(legal_name) <= 200),
  address text check (char_length(address) <= 500),
  tax_id text check (char_length(tax_id) <= 80),
  vat_id text check (char_length(vat_id) <= 80),
  bank_name text check (char_length(bank_name) <= 120),
  iban text check (char_length(iban) <= 60),
  bic text check (char_length(bic) <= 30),
  email text check (char_length(email) <= 200),
  phone text check (char_length(phone) <= 60),
  number_prefix text not null default 'AX' check (number_prefix ~ '^[A-Za-z0-9]{1,6}$'),
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);
create index invoice_settings_updater_idx on public.invoice_settings(updated_by);
insert into public.invoice_settings (id, legal_name)
select 1, company_name from public.company_settings order by id limit 1
on conflict do nothing;
insert into public.invoice_settings (id) values (1) on conflict do nothing;

-- Last number used in each year, so numbers never repeat or skip.
create table public.invoice_counters (
  year integer primary key check (year between 2000 and 2100),
  last_number integer not null default 0
);

create table public.invoices (
  id uuid primary key default gen_random_uuid(),
  number text unique,
  status text not null default 'draft' check (status in ('draft','issued','cancelled')),
  project_id uuid not null references public.projects(id) on delete restrict,
  entry_id uuid references public.finance_entries(id) on delete restrict,
  client_name text not null check (char_length(client_name) between 2 and 200),
  client_address text check (char_length(client_address) <= 500),
  client_tax_id text check (char_length(client_tax_id) <= 80),
  language text not null default 'sq' check (language in ('sq','en','de')),
  currency text not null check (currency in ('EUR','CHF','USD')),
  issue_date date not null,
  due_date date not null,
  vat_percent numeric(5,2) not null default 0 check (vat_percent >= 0 and vat_percent <= 100),
  lines jsonb not null default '[]'::jsonb,
  notes text check (char_length(notes) <= 1500),
  net_amount numeric(18,2),
  vat_amount numeric(18,2),
  total_amount numeric(18,2),
  issuer jsonb,
  cancel_reason text,
  created_by uuid references public.profiles(id) on delete set null,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (due_date >= issue_date),
  check ((status = 'draft') = (number is null))
);
create index invoices_project_idx on public.invoices(project_id);
create index invoices_entry_idx on public.invoices(entry_id);
create index invoices_creator_idx on public.invoices(created_by);

alter table public.invoice_settings enable row level security;
alter table public.invoice_counters enable row level security;
alter table public.invoices enable row level security;
revoke all on public.invoice_settings, public.invoice_counters, public.invoices from anon, authenticated;
grant select on public.invoice_settings, public.invoices to authenticated;
grant all on public.invoice_settings, public.invoice_counters, public.invoices to service_role;
create policy invoice_settings_read on public.invoice_settings for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy invoices_read on public.invoices for select to authenticated
  using (atomx_okr_private.is_active_owner());

-- Totals in cents so nothing is lost: each line rounded, then VAT on the net.
create function public.invoice_totals(p_lines jsonb, p_vat numeric)
returns jsonb language plpgsql immutable set search_path = pg_catalog, public as $$
declare v_net numeric := 0; v_line jsonb; v_amount numeric; v_vat numeric;
begin
  for v_line in select * from jsonb_array_elements(p_lines) loop
    v_amount := round((v_line->>'quantity')::numeric * (v_line->>'unit_price')::numeric, 2);
    v_net := v_net + v_amount;
  end loop;
  v_vat := round(v_net * coalesce(p_vat, 0) / 100, 2);
  return jsonb_build_object('net', v_net, 'vat', v_vat, 'total', v_net + v_vat);
end $$;

create function public.invoice_check_lines(p_lines jsonb)
returns jsonb language plpgsql set search_path = pg_catalog, public as $$
declare v_line jsonb; v_clean jsonb := '[]'::jsonb; v_desc text; v_qty numeric; v_price numeric;
begin
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'Shto së paku një rresht.' using errcode = '22023';
  end if;
  if jsonb_array_length(p_lines) > 40 then
    raise exception 'Fatura mund të ketë më së shumti 40 rreshta.' using errcode = '22023';
  end if;
  for v_line in select * from jsonb_array_elements(p_lines) loop
    v_desc := atomx_okr_private.clean_text(v_line->>'description', 2, 400, 'Përshkrimi i rreshtit');
    v_qty := (v_line->>'quantity')::numeric;
    v_price := (v_line->>'unit_price')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 1000000 or v_qty <> round(v_qty, 3) then
      raise exception 'Sasia duhet të jetë pozitive.' using errcode = '22023';
    end if;
    if v_price is null or v_price < 0 or v_price > 1000000000 or v_price <> round(v_price, 2) then
      raise exception 'Çmimi duhet të jetë pozitiv me deri 2 shifra dhjetore.' using errcode = '22023';
    end if;
    v_clean := v_clean || jsonb_build_object('description', v_desc, 'quantity', v_qty, 'unit_price', v_price);
  end loop;
  return v_clean;
end $$;

create function public.invoice_save_issuer(p_actor uuid, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  update public.invoice_settings set
    legal_name = atomx_okr_private.clean_text(p_data->>'legal_name', 0, 200, 'Emri i kompanisë'),
    address = atomx_okr_private.clean_text(p_data->>'address', 0, 500, 'Adresa'),
    tax_id = atomx_okr_private.clean_text(p_data->>'tax_id', 0, 80, 'Numri fiskal'),
    vat_id = atomx_okr_private.clean_text(p_data->>'vat_id', 0, 80, 'Numri i TVSH-së'),
    bank_name = atomx_okr_private.clean_text(p_data->>'bank_name', 0, 120, 'Banka'),
    iban = atomx_okr_private.clean_text(p_data->>'iban', 0, 60, 'IBAN'),
    bic = atomx_okr_private.clean_text(p_data->>'bic', 0, 30, 'BIC'),
    email = atomx_okr_private.clean_text(p_data->>'email', 0, 200, 'Email'),
    phone = atomx_okr_private.clean_text(p_data->>'phone', 0, 60, 'Telefoni'),
    number_prefix = coalesce(nullif(upper(trim(p_data->>'number_prefix')), ''), 'AX'),
    updated_by = p_actor, updated_at = now()
  where id = 1;
  perform atomx_okr_private.log_event('invoice_settings', gen_random_uuid(), 'saved', p_actor, v_name, null,
    jsonb_build_object('legal_name', p_data->>'legal_name'));
  return jsonb_build_object('ok', true);
end $$;

create function public.invoice_save_draft(p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.invoices; v_row public.invoices; v_lines jsonb;
        v_project uuid := (p_data->>'project_id')::uuid;
        v_issue date := (p_data->>'issue_date')::date; v_due date := (p_data->>'due_date')::date;
        v_vat numeric := coalesce((p_data->>'vat_percent')::numeric, 0);
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if not exists (select 1 from public.projects where id = v_project) then
    raise exception 'Projekti nuk u gjet.' using errcode = 'P0002';
  end if;
  if v_issue is null or v_due is null or v_due < v_issue then
    raise exception 'Afati nuk mund të jetë para datës së faturës.' using errcode = '22023';
  end if;
  if v_vat < 0 or v_vat > 100 then raise exception 'TVSH duhet të jetë 0 deri 100.' using errcode = '22023'; end if;
  v_lines := public.invoice_check_lines(p_data->'lines');
  if p_id is null then
    insert into public.invoices (project_id, client_name, client_address, client_tax_id, language, currency,
      issue_date, due_date, vat_percent, lines, notes, created_by)
    values (v_project, atomx_okr_private.clean_text(p_data->>'client_name', 2, 200, 'Klienti'),
      atomx_okr_private.clean_text(p_data->>'client_address', 0, 500, 'Adresa e klientit'),
      atomx_okr_private.clean_text(p_data->>'client_tax_id', 0, 80, 'Numri fiskal i klientit'),
      coalesce(p_data->>'language', 'sq'), p_data->>'currency', v_issue, v_due, v_vat, v_lines,
      atomx_okr_private.clean_text(p_data->>'notes', 0, 1500, 'Shënimet'), p_actor)
    returning * into v_row;
  else
    select * into v_old from public.invoices where id = p_id for update;
    if not found then raise exception 'Fatura nuk u gjet.' using errcode = 'P0002'; end if;
    if v_old.status <> 'draft' then raise exception 'Fatura e lëshuar nuk ndryshohet.' using errcode = '22023'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Fatura është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
    end if;
    update public.invoices set project_id = v_project,
      client_name = atomx_okr_private.clean_text(p_data->>'client_name', 2, 200, 'Klienti'),
      client_address = atomx_okr_private.clean_text(p_data->>'client_address', 0, 500, 'Adresa e klientit'),
      client_tax_id = atomx_okr_private.clean_text(p_data->>'client_tax_id', 0, 80, 'Numri fiskal i klientit'),
      language = coalesce(p_data->>'language', 'sq'), currency = p_data->>'currency',
      issue_date = v_issue, due_date = v_due, vat_percent = v_vat, lines = v_lines,
      notes = atomx_okr_private.clean_text(p_data->>'notes', 0, 1500, 'Shënimet'),
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
  end if;
  perform atomx_okr_private.log_event('invoice', v_row.id,
    case when p_id is null then 'draft_created' else 'draft_updated' end, p_actor, v_name, null,
    jsonb_build_object('project_id', v_project));
  return to_jsonb(v_row);
end $$;

create function public.invoice_issue(p_actor uuid, p_id uuid, p_expected_revision integer)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_inv public.invoices; v_set public.invoice_settings; v_totals jsonb; v_n integer;
        v_number text; v_entry uuid; v_project text; v_year integer;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_inv from public.invoices where id = p_id for update;
  if not found then raise exception 'Fatura nuk u gjet.' using errcode = 'P0002'; end if;
  if v_inv.status <> 'draft' then raise exception 'Fatura është lëshuar tashmë.' using errcode = '22023'; end if;
  if v_inv.revision <> p_expected_revision then
    raise exception 'Fatura është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
  end if;
  select * into v_set from public.invoice_settings where id = 1;
  if coalesce(v_set.legal_name, '') = '' or coalesce(v_set.address, '') = '' or coalesce(v_set.iban, '') = '' then
    raise exception 'Plotëso të dhënat e kompanisë (emri, adresa dhe IBAN) para se të lëshosh faturë.' using errcode = '22023';
  end if;
  v_totals := public.invoice_totals(v_inv.lines, v_inv.vat_percent);
  if (v_totals->>'total')::numeric <= 0 then
    raise exception 'Totali i faturës duhet të jetë më i madh se zero.' using errcode = '22023';
  end if;
  v_year := extract(year from v_inv.issue_date)::integer;
  insert into public.invoice_counters (year, last_number) values (v_year, 1)
  on conflict (year) do update set last_number = public.invoice_counters.last_number + 1
  returning last_number into v_n;
  v_number := v_set.number_prefix || '-' || v_year || '-' || lpad(v_n::text, 3, '0');
  select name into v_project from public.projects where id = v_inv.project_id;

  insert into public.finance_entries (kind, category, stage, amount, currency, entry_date, due_date,
    project_id, description, counterparty, invoice_number, created_by)
  values ('revenue', 'project', 'invoiced', (v_totals->>'total')::numeric, v_inv.currency, v_inv.issue_date,
    v_inv.due_date, v_inv.project_id,
    atomx_okr_private.clean_text('Faturë ' || v_number || ' – ' || v_project, 2, 500, 'Përshkrimi'),
    v_inv.client_name, v_number, p_actor)
  returning id into v_entry;

  update public.invoices set status = 'issued', number = v_number, entry_id = v_entry,
    net_amount = (v_totals->>'net')::numeric, vat_amount = (v_totals->>'vat')::numeric,
    total_amount = (v_totals->>'total')::numeric,
    issuer = to_jsonb(v_set) - 'updated_by' - 'updated_at',
    revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_inv;
  perform atomx_okr_private.log_event('invoice', p_id, 'issued', p_actor, v_name, null,
    jsonb_build_object('number', v_number, 'total', v_inv.total_amount, 'currency', v_inv.currency));
  return to_jsonb(v_inv);
end $$;

-- A drafts can be deleted; an issued invoice is cancelled and keeps its number.
create function public.invoice_delete_draft(p_actor uuid, p_id uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_inv public.invoices;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_inv from public.invoices where id = p_id for update;
  if not found then raise exception 'Fatura nuk u gjet.' using errcode = 'P0002'; end if;
  if v_inv.status <> 'draft' then raise exception 'Vetëm drafti fshihet. Fatura e lëshuar anulohet.' using errcode = '22023'; end if;
  delete from public.invoices where id = p_id;
  perform atomx_okr_private.log_event('invoice', p_id, 'draft_deleted', p_actor, v_name, null, '{}'::jsonb);
  return jsonb_build_object('ok', true);
end $$;

create function public.invoice_cancel(p_actor uuid, p_id uuid, p_reason text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_inv public.invoices; v_reason text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  v_reason := atomx_okr_private.clean_text(p_reason, 3, 1000, 'Arsyeja');
  select * into v_inv from public.invoices where id = p_id for update;
  if not found then raise exception 'Fatura nuk u gjet.' using errcode = 'P0002'; end if;
  if v_inv.status <> 'issued' then raise exception 'Vetëm fatura e lëshuar anulohet.' using errcode = '22023'; end if;
  -- The ledger entry is voided too; the guard refuses if payments are recorded.
  update public.finance_entries set stage = 'void', paid_on = null, revision = revision + 1, updated_at = now()
  where id = v_inv.entry_id;
  update public.invoices set status = 'cancelled', cancel_reason = v_reason, revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_inv;
  perform atomx_okr_private.log_event('invoice', p_id, 'cancelled', p_actor, v_name, v_reason,
    jsonb_build_object('number', v_inv.number));
  return to_jsonb(v_inv);
end $$;

revoke all on function public.invoice_totals(jsonb,numeric) from public, anon, authenticated;
revoke all on function public.invoice_check_lines(jsonb) from public, anon, authenticated;
revoke all on function public.invoice_save_issuer(uuid,jsonb) from public, anon, authenticated;
revoke all on function public.invoice_save_draft(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.invoice_issue(uuid,uuid,integer) from public, anon, authenticated;
revoke all on function public.invoice_delete_draft(uuid,uuid) from public, anon, authenticated;
revoke all on function public.invoice_cancel(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.invoice_totals(jsonb,numeric) to service_role;
grant execute on function public.invoice_check_lines(jsonb) to service_role;
grant execute on function public.invoice_save_issuer(uuid,jsonb) to service_role;
grant execute on function public.invoice_save_draft(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.invoice_issue(uuid,uuid,integer) to service_role;
grant execute on function public.invoice_delete_draft(uuid,uuid) to service_role;
grant execute on function public.invoice_cancel(uuid,uuid,text) to service_role;

notify pgrst, 'reload schema';
commit;
