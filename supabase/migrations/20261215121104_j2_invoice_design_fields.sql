begin;
set local lock_timeout = '5s';

-- Fields the invoice layout needs: supply date, unit per line, discount, payment
-- method, a billing summary, and more client details. All optional, so existing
-- drafts keep working.
alter table public.invoices
  add column supply_date date,
  add column discount_amount numeric(18,2) not null default 0 check (discount_amount >= 0),
  add column payment_method text check (char_length(payment_method) <= 80),
  add column summary text check (char_length(summary) <= 600),
  add column client_business_id text check (char_length(client_business_id) <= 80),
  add column client_phone text check (char_length(client_phone) <= 60),
  add column client_contact text check (char_length(client_contact) <= 200);

drop function public.invoice_totals(jsonb, numeric);
-- Lines first, then the discount, then VAT on what is left (cents rounded each step).
create function public.invoice_totals(p_lines jsonb, p_vat numeric, p_discount numeric default 0)
returns jsonb language plpgsql immutable set search_path = pg_catalog, public as $$
declare v_sub numeric := 0; v_line jsonb; v_net numeric; v_vat numeric;
begin
  for v_line in select * from jsonb_array_elements(p_lines) loop
    v_sub := v_sub + round((v_line->>'quantity')::numeric * (v_line->>'unit_price')::numeric, 2);
  end loop;
  if coalesce(p_discount, 0) < 0 or coalesce(p_discount, 0) > v_sub then
    raise exception 'Zbritja nuk mund të kalojë shumën e rreshtave.' using errcode = '22023';
  end if;
  v_net := v_sub - coalesce(p_discount, 0);
  v_vat := round(v_net * coalesce(p_vat, 0) / 100, 2);
  return jsonb_build_object('subtotal', v_sub, 'discount', coalesce(p_discount, 0), 'net', v_net,
    'vat', v_vat, 'total', v_net + v_vat);
end $$;
revoke all on function public.invoice_totals(jsonb,numeric,numeric) from public, anon, authenticated;
grant execute on function public.invoice_totals(jsonb,numeric,numeric) to service_role;

create or replace function public.invoice_check_lines(p_lines jsonb)
returns jsonb language plpgsql set search_path = pg_catalog, public as $$
declare v_line jsonb; v_clean jsonb := '[]'::jsonb; v_desc text; v_qty numeric; v_price numeric; v_unit text;
begin
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'Shto së paku një rresht.' using errcode = '22023';
  end if;
  if jsonb_array_length(p_lines) > 40 then
    raise exception 'Fatura mund të ketë më së shumti 40 rreshta.' using errcode = '22023';
  end if;
  for v_line in select * from jsonb_array_elements(p_lines) loop
    v_desc := atomx_okr_private.clean_text(v_line->>'description', 2, 400, 'Përshkrimi i rreshtit');
    v_unit := atomx_okr_private.clean_text(v_line->>'unit', 0, 20, 'Njësia');
    v_qty := (v_line->>'quantity')::numeric;
    v_price := (v_line->>'unit_price')::numeric;
    if v_qty is null or v_qty <= 0 or v_qty > 1000000 or v_qty <> round(v_qty, 3) then
      raise exception 'Sasia duhet të jetë pozitive.' using errcode = '22023';
    end if;
    if v_price is null or v_price < 0 or v_price > 1000000000 or v_price <> round(v_price, 2) then
      raise exception 'Çmimi duhet të jetë pozitiv me deri 2 shifra dhjetore.' using errcode = '22023';
    end if;
    v_clean := v_clean || jsonb_build_object('description', v_desc, 'unit', v_unit, 'quantity', v_qty, 'unit_price', v_price);
  end loop;
  return v_clean;
end $$;

create or replace function public.invoice_save_draft(p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.invoices; v_row public.invoices; v_lines jsonb;
        v_project uuid := (p_data->>'project_id')::uuid;
        v_issue date := (p_data->>'issue_date')::date; v_due date := (p_data->>'due_date')::date;
        v_supply date := (p_data->>'supply_date')::date;
        v_vat numeric := coalesce((p_data->>'vat_percent')::numeric, 0);
        v_discount numeric := coalesce((p_data->>'discount')::numeric, 0);
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if not exists (select 1 from public.projects where id = v_project) then
    raise exception 'Projekti nuk u gjet.' using errcode = 'P0002';
  end if;
  if v_issue is null or v_due is null or v_due < v_issue then
    raise exception 'Afati nuk mund të jetë para datës së faturës.' using errcode = '22023';
  end if;
  if v_vat < 0 or v_vat > 100 then raise exception 'TVSH duhet të jetë 0 deri 100.' using errcode = '22023'; end if;
  if v_discount <> round(v_discount, 2) then raise exception 'Zbritja ka deri 2 shifra dhjetore.' using errcode = '22023'; end if;
  v_lines := public.invoice_check_lines(p_data->'lines');
  perform public.invoice_totals(v_lines, v_vat, v_discount);
  if p_id is null then
    insert into public.invoices (project_id, client_name, client_address, client_tax_id, client_business_id,
      client_phone, client_contact, language, currency, issue_date, due_date, supply_date, vat_percent,
      discount_amount, payment_method, summary, lines, notes, created_by)
    values (v_project, atomx_okr_private.clean_text(p_data->>'client_name', 2, 200, 'Klienti'),
      atomx_okr_private.clean_text(p_data->>'client_address', 0, 500, 'Adresa e klientit'),
      atomx_okr_private.clean_text(p_data->>'client_tax_id', 0, 80, 'Numri fiskal i klientit'),
      atomx_okr_private.clean_text(p_data->>'client_business_id', 0, 80, 'Numri i biznesit'),
      atomx_okr_private.clean_text(p_data->>'client_phone', 0, 60, 'Telefoni i klientit'),
      atomx_okr_private.clean_text(p_data->>'client_contact', 0, 200, 'Përfaqësuesi'),
      coalesce(p_data->>'language', 'sq'), p_data->>'currency', v_issue, v_due, v_supply, v_vat,
      v_discount, atomx_okr_private.clean_text(p_data->>'payment_method', 0, 80, 'Mënyra e pagesës'),
      atomx_okr_private.clean_text(p_data->>'summary', 0, 600, 'Përmbledhja'), v_lines,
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
      client_business_id = atomx_okr_private.clean_text(p_data->>'client_business_id', 0, 80, 'Numri i biznesit'),
      client_phone = atomx_okr_private.clean_text(p_data->>'client_phone', 0, 60, 'Telefoni i klientit'),
      client_contact = atomx_okr_private.clean_text(p_data->>'client_contact', 0, 200, 'Përfaqësuesi'),
      language = coalesce(p_data->>'language', 'sq'), currency = p_data->>'currency',
      issue_date = v_issue, due_date = v_due, supply_date = v_supply, vat_percent = v_vat,
      discount_amount = v_discount,
      payment_method = atomx_okr_private.clean_text(p_data->>'payment_method', 0, 80, 'Mënyra e pagesës'),
      summary = atomx_okr_private.clean_text(p_data->>'summary', 0, 600, 'Përmbledhja'),
      lines = v_lines,
      notes = atomx_okr_private.clean_text(p_data->>'notes', 0, 1500, 'Shënimet'),
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
  end if;
  perform atomx_okr_private.log_event('invoice', v_row.id,
    case when p_id is null then 'draft_created' else 'draft_updated' end, p_actor, v_name, null,
    jsonb_build_object('project_id', v_project));
  return to_jsonb(v_row);
end $$;

create or replace function public.invoice_issue(p_actor uuid, p_id uuid, p_expected_revision integer)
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
  v_totals := public.invoice_totals(v_inv.lines, v_inv.vat_percent, v_inv.discount_amount);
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

notify pgrst, 'reload schema';
commit;
