begin;
set local lock_timeout = '5s';

-- Client project contract and change requests. Money received stays in finance_entries. Additive only.
create table public.project_contracts (
  project_id uuid primary key references public.projects(id) on delete restrict,
  client_name text not null check (char_length(client_name) between 2 and 200),
  contract_value numeric(18,2) not null check (contract_value > 0),
  currency char(3) not null check (currency in ('EUR','CHF','USD')),
  signed_on date,
  scope text check (char_length(scope) <= 4000),
  estimated_hours numeric(10,2) check (estimated_hours >= 0),
  estimated_cost numeric(18,2) check (estimated_cost >= 0),
  warranty_until date,
  maintenance_terms text check (char_length(maintenance_terms) <= 2000),
  revision integer not null default 0,
  updated_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index project_contracts_updater_idx on public.project_contracts(updated_by);

create table public.project_change_requests (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.project_contracts(project_id) on delete restrict,
  title text not null check (char_length(title) between 2 and 200),
  description text check (char_length(description) <= 4000),
  -- Additional billable amount in the contract currency; 0 = at no charge.
  amount numeric(18,2) not null default 0 check (amount >= 0),
  extra_hours numeric(10,2) check (extra_hours >= 0),
  status text not null default 'proposed' check (status in ('proposed','approved','rejected')),
  client_approver text check (char_length(client_approver) <= 200),
  decided_on date,
  decision_note text check (char_length(decision_note) <= 1000),
  revision integer not null default 0,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index project_change_requests_project_idx on public.project_change_requests(project_id, created_at);
create index project_change_requests_creator_idx on public.project_change_requests(created_by);

alter table public.project_contracts enable row level security;
alter table public.project_change_requests enable row level security;
revoke all on public.project_contracts, public.project_change_requests from anon, authenticated;
grant select on public.project_contracts, public.project_change_requests to authenticated;
grant all on public.project_contracts, public.project_change_requests to service_role;
create policy project_contracts_read on public.project_contracts for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy project_change_requests_read on public.project_change_requests for select to authenticated
  using (atomx_okr_private.is_active_owner());

create function public.contract_save(p_actor uuid, p_project uuid, p_expected_revision integer, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.project_contracts; v_row public.project_contracts; v_new boolean;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  select * into v_old from public.project_contracts where project_id = p_project for update;
  v_new := not found;
  if not v_new and v_old.revision <> p_expected_revision then
    raise exception 'Kontrata është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if coalesce((p_data->>'contract_value')::numeric, 0) <= 0 then
    raise exception 'Shkruaj vlerën e kontratës.' using errcode = '22023';
  end if;
  if coalesce(p_data->>'currency', '') not in ('EUR','CHF','USD') then
    raise exception 'Zgjidh monedhën.' using errcode = '22023';
  end if;
  -- Change requests are amounts in the contract currency.
  if not v_new and p_data->>'currency' <> v_old.currency
     and exists (select 1 from public.project_change_requests where project_id = p_project) then
    raise exception 'Monedha nuk ndryshohet pasi ka kërkesa për ndryshim.' using errcode = '22023';
  end if;
  insert into public.project_contracts as c (project_id, client_name, contract_value, currency, signed_on, scope,
    estimated_hours, estimated_cost, warranty_until, maintenance_terms, updated_by)
  values (p_project, atomx_okr_private.clean_text(p_data->>'client_name', 2, 200, 'Klienti'),
    (p_data->>'contract_value')::numeric, p_data->>'currency', (p_data->>'signed_on')::date,
    atomx_okr_private.clean_text(p_data->>'scope', 0, 4000, 'Fushëveprimi'),
    (p_data->>'estimated_hours')::numeric, (p_data->>'estimated_cost')::numeric,
    (p_data->>'warranty_until')::date,
    atomx_okr_private.clean_text(p_data->>'maintenance_terms', 0, 2000, 'Mirëmbajtja'), p_actor)
  on conflict (project_id) do update set client_name = excluded.client_name,
    contract_value = excluded.contract_value, currency = excluded.currency, signed_on = excluded.signed_on,
    scope = excluded.scope, estimated_hours = excluded.estimated_hours, estimated_cost = excluded.estimated_cost,
    warranty_until = excluded.warranty_until, maintenance_terms = excluded.maintenance_terms,
    updated_by = p_actor, updated_at = now(), revision = c.revision + 1
  returning * into v_row;
  perform atomx_okr_private.log_event('contract', p_project, case when v_new then 'created' else 'updated' end,
    p_actor, v_name, null, jsonb_build_object('value', v_row.contract_value, 'currency', v_row.currency,
      'previous_value', v_old.contract_value));
  return to_jsonb(v_row);
end $$;

create function public.contract_add_change(p_actor uuid, p_project uuid, p_data jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.project_change_requests;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.project_contracts where project_id = p_project for share;
  if not found then raise exception 'Regjistro kontratën së pari.' using errcode = '22023'; end if;
  insert into public.project_change_requests (project_id, title, description, amount, extra_hours, created_by)
  values (p_project, atomx_okr_private.clean_text(p_data->>'title', 2, 200, 'Titulli'),
    atomx_okr_private.clean_text(p_data->>'description', 0, 4000, 'Përshkrimi'),
    coalesce((p_data->>'amount')::numeric, 0), (p_data->>'extra_hours')::numeric, p_actor)
  returning * into v_row;
  perform atomx_okr_private.log_event('contract', p_project, 'change_proposed', p_actor, v_name, null,
    jsonb_build_object('change_id', v_row.id, 'amount', v_row.amount));
  return to_jsonb(v_row);
end $$;

-- Approval records who at the client agreed and when. A decision is final.
create function public.contract_decide_change(
  p_actor uuid, p_project uuid, p_id uuid, p_expected_revision integer, p_status text,
  p_client_approver text, p_decided_on date, p_note text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.project_change_requests; v_row public.project_change_requests;
        v_approver text; v_note text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_old from public.project_change_requests where id = p_id and project_id = p_project for update;
  if not found then raise exception 'Kërkesa nuk u gjet.' using errcode = 'P0002'; end if;
  if v_old.revision <> p_expected_revision or v_old.status <> 'proposed' then
    raise exception 'Kërkesa është vendosur ndërkohë. Rifresko faqen.' using errcode = 'PT409';
  end if;
  v_approver := atomx_okr_private.clean_text(p_client_approver, 0, 200, 'Aprovuesi i klientit');
  v_note := atomx_okr_private.clean_text(p_note, 0, 1000, 'Shënimi');
  if p_status = 'approved' then
    if v_approver is null or p_decided_on is null then
      raise exception 'Shkruaj kush te klienti e aprovoi dhe kur.' using errcode = '22023';
    end if;
    if p_decided_on > current_date then raise exception 'Data e aprovimit nuk mund të jetë në të ardhmen.' using errcode = '22023'; end if;
  elsif p_status = 'rejected' then
    if v_note is null then raise exception 'Shkruaj pse refuzohet.' using errcode = '22023'; end if;
  else
    raise exception 'Zgjidh vendimin.' using errcode = '22023';
  end if;
  update public.project_change_requests set status = p_status, client_approver = v_approver,
    decided_on = coalesce(p_decided_on, current_date), decision_note = v_note, revision = revision + 1
  where id = p_id returning * into v_row;
  perform atomx_okr_private.log_event('contract', p_project, 'change_' || p_status, p_actor, v_name, v_note,
    jsonb_build_object('change_id', p_id, 'amount', v_row.amount, 'client_approver', v_approver));
  return to_jsonb(v_row);
end $$;

revoke all on function public.contract_save(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.contract_add_change(uuid,uuid,jsonb) from public, anon, authenticated;
revoke all on function public.contract_decide_change(uuid,uuid,uuid,integer,text,text,date,text) from public, anon, authenticated;
grant execute on function public.contract_save(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.contract_add_change(uuid,uuid,jsonb) to service_role;
grant execute on function public.contract_decide_change(uuid,uuid,uuid,integer,text,text,date,text) to service_role;

notify pgrst, 'reload schema';
commit;
