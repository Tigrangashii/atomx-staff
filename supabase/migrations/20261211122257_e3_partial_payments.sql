begin;
set local lock_timeout = '5s';

-- Part payments of an invoice. The entry stays "invoiced" until the payments
-- reach its amount, then it becomes "paid". Director only, like all finance.
create table public.finance_payments (
  id uuid primary key default gen_random_uuid(),
  entry_id uuid not null references public.finance_entries(id) on delete cascade,
  amount numeric(18,2) not null check (amount > 0),
  paid_on date not null,
  note text check (char_length(note) <= 300),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index finance_payments_entry_idx on public.finance_payments(entry_id);
create index finance_payments_creator_idx on public.finance_payments(created_by);
alter table public.finance_payments enable row level security;
revoke all on public.finance_payments from anon, authenticated;
grant select on public.finance_payments to authenticated;
grant all on public.finance_payments to service_role;
create policy finance_payments_read on public.finance_payments for select to authenticated
  using (atomx_okr_private.is_active_owner());

-- An invoice with money already recorded cannot be changed in a way that
-- would make that money disappear or exceed the invoice.
create function public.finance_guard_paid_entry()
returns trigger language plpgsql security invoker set search_path = pg_catalog, public as $$
declare v_paid numeric;
begin
  select coalesce(sum(amount), 0) into v_paid from public.finance_payments where entry_id = new.id;
  if v_paid = 0 then return new; end if;
  if new.stage not in ('invoiced','paid') then
    raise exception 'Kjo faturë ka pagesa të regjistruara. Hiqi pagesat së pari.' using errcode = '22023';
  end if;
  if new.amount < v_paid or new.currency <> old.currency or new.kind <> old.kind
     or (old.stage = 'paid' and new.stage = 'paid' and new.amount <> old.amount) then
    raise exception 'Shuma, monedha ose lloji nuk përputhen me pagesat e regjistruara.' using errcode = '22023';
  end if;
  if old.stage = 'paid' and new.stage = 'invoiced' and v_paid >= new.amount then
    raise exception 'Fatura është paguar e tëra. Hiqe pagesën që është gabim.' using errcode = '22023';
  end if;
  return new;
end $$;
revoke all on function public.finance_guard_paid_entry() from public, anon, authenticated;
create trigger finance_entries_guard_paid before update on public.finance_entries
  for each row execute function public.finance_guard_paid_entry();

create function public.finance_add_payment(
  p_actor uuid, p_entry uuid, p_expected_revision integer, p_amount numeric, p_paid_on date, p_note text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_entry public.finance_entries; v_paid numeric; v_id uuid; v_note text; v_full boolean;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_entry from public.finance_entries where id = p_entry for update;
  if not found then raise exception 'Transaksioni nuk u gjet.' using errcode = 'P0002'; end if;
  if v_entry.revision <> p_expected_revision then
    raise exception 'Transaksioni është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if v_entry.stage <> 'invoiced' then
    raise exception 'Pagesat shtohen vetëm te faturat (gjendja "E faturuar").' using errcode = '22023';
  end if;
  if p_amount is null or p_amount <= 0 or p_amount <> round(p_amount, 2) then
    raise exception 'Shuma duhet të jetë pozitive me deri 2 shifra dhjetore.' using errcode = '22023';
  end if;
  if p_paid_on is null or p_paid_on > (now() at time zone 'Europe/Budapest')::date then
    raise exception 'Vendos datën e pagesës, jo në të ardhmen.' using errcode = '22023';
  end if;
  select coalesce(sum(amount), 0) into v_paid from public.finance_payments where entry_id = p_entry;
  if v_paid + p_amount > v_entry.amount then
    raise exception 'Pagesa kalon shumën e mbetur (%).', v_entry.amount - v_paid using errcode = '22023';
  end if;
  v_note := atomx_okr_private.clean_text(p_note, 0, 300, 'Shënimi');
  insert into public.finance_payments (entry_id, amount, paid_on, note, created_by)
  values (p_entry, p_amount, p_paid_on, v_note, p_actor) returning id into v_id;
  v_full := v_paid + p_amount = v_entry.amount;
  update public.finance_entries set
    stage = case when v_full then 'paid' else stage end,
    paid_on = case when v_full then (select max(paid_on) from public.finance_payments where entry_id = p_entry) end,
    revision = revision + 1, updated_at = now()
  where id = p_entry;
  perform atomx_okr_private.log_event('finance_entry', p_entry, 'payment_added', p_actor, v_name, v_note,
    jsonb_build_object('amount', p_amount, 'paid_on', p_paid_on, 'paid_in_full', v_full));
  return jsonb_build_object('id', v_id, 'paidInFull', v_full, 'left', v_entry.amount - v_paid - p_amount);
end $$;

create function public.finance_remove_payment(p_actor uuid, p_payment uuid, p_reason text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_pay public.finance_payments; v_reason text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  v_reason := atomx_okr_private.clean_text(p_reason, 3, 1000, 'Arsyeja');
  select * into v_pay from public.finance_payments where id = p_payment;
  if not found then raise exception 'Pagesa nuk u gjet.' using errcode = 'P0002'; end if;
  perform 1 from public.finance_entries where id = v_pay.entry_id for update;
  delete from public.finance_payments where id = p_payment;
  update public.finance_entries set
    stage = case when stage = 'paid' then 'invoiced' else stage end, paid_on = null,
    revision = revision + 1, updated_at = now()
  where id = v_pay.entry_id;
  perform atomx_okr_private.log_event('finance_entry', v_pay.entry_id, 'payment_removed', p_actor, v_name, v_reason,
    to_jsonb(v_pay));
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.finance_add_payment(uuid,uuid,integer,numeric,date,text) from public, anon, authenticated;
revoke all on function public.finance_remove_payment(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.finance_add_payment(uuid,uuid,integer,numeric,date,text) to service_role;
grant execute on function public.finance_remove_payment(uuid,uuid,text) to service_role;

notify pgrst, 'reload schema';
commit;
