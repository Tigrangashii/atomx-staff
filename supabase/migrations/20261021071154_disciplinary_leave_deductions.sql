-- After equipment_return_cycle. Apply in isolated Dev before the matching app.
-- No historical backfill; base annual entitlement and attendance remain unchanged.
-- Negative remaining leave is intentional and represents days awaiting compensation.
begin;
set local lock_timeout = '5s';

create table public.disciplinary_leave_deductions (
  case_id uuid primary key references public.hr_cases(id) on delete restrict,
  event_id uuid not null unique references public.hr_case_events(id) on delete restrict,
  employee_id uuid references public.profiles(id) on delete set null,
  employee_name text not null,
  days integer not null check (days between 1 and 365),
  approved_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index disciplinary_leave_deductions_employee_idx
  on public.disciplinary_leave_deductions(employee_id,created_at);
create index disciplinary_leave_deductions_approver_idx
  on public.disciplinary_leave_deductions(approved_by);
comment on table public.disciplinary_leave_deductions is
  'One immutable deduction per approved disciplinary case. Balance = base entitlement - approved annual leave - deductions. No automatic work credit or yearly reset.';

alter table public.disciplinary_leave_deductions enable row level security;
revoke all on public.disciplinary_leave_deductions from public,anon,authenticated,service_role;
grant select on public.disciplinary_leave_deductions to authenticated,service_role;
create policy disciplinary_leave_deductions_read on public.disciplinary_leave_deductions
for select to authenticated using (
  exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.is_active
    and (p.id=employee_id or p.role in ('owner','manager')))
);

create function atomx_hr_private.disciplinary_deduction_days(d jsonb)
returns integer language plpgsql immutable security invoker set search_path=pg_catalog,public as $$
declare v_days numeric;
begin
  if jsonb_typeof(d) is distinct from 'object' then
    raise exception 'Të dhëna të pavlefshme.' using errcode='23514';
  end if;
  -- Missing means a legacy/non-deducting measure, never an inferred suspension duration.
  if not (d ? 'leave_deduction_days') then return 0; end if;
  if jsonb_typeof(d->'leave_deduction_days') is distinct from 'number' then
    raise exception 'Ditët e zbritjes duhet të jenë numër i plotë nga 0 deri në 365.' using errcode='23514';
  end if;
  v_days:=(d->>'leave_deduction_days')::numeric;
  if v_days<>trunc(v_days) or v_days not between 0 and 365 then
    raise exception 'Ditët e zbritjes duhet të jenë numër i plotë nga 0 deri në 365.' using errcode='23514';
  end if;
  return v_days::integer;
end $$;
revoke all on function atomx_hr_private.disciplinary_deduction_days(jsonb) from public,anon,authenticated;
grant execute on function atomx_hr_private.disciplinary_deduction_days(jsonb) to service_role;

create function atomx_hr_private.validate_disciplinary_deduction()
returns trigger language plpgsql security invoker set search_path=pg_catalog,public as $$
begin
  if new.kind='disciplinary' then
    perform atomx_hr_private.disciplinary_deduction_days(new.details);
  end if;
  return new;
end $$;
revoke all on function atomx_hr_private.validate_disciplinary_deduction() from public,anon,authenticated;
create trigger hr_case_deduction_details before insert or update of details,kind on public.hr_cases
for each row execute function atomx_hr_private.validate_disciplinary_deduction();

-- record_event runs as the database owner, after the RPC's authorization and row lock.
-- This trigger shares that transaction: audit or deduction failure rolls approval back.
-- It is not an independently callable write API; even service_role has SELECT only.
create function atomx_hr_private.record_disciplinary_deduction()
returns trigger language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; v_days integer;
begin
  if new.action<>'approve' then return new; end if;
  select * into c from public.hr_cases where id=new.case_id for update;
  if c.kind<>'disciplinary' then return new; end if;
  if c.state<>'approved' or c.stage<>'director' or c.employee_id is null
    or new.actor_role<>'owner' or new.actor_id is null or new.actor_id=c.employee_id
    or not exists(select 1 from public.profiles where id=new.actor_id and role='owner' and is_active)
    or new.snapshot is distinct from to_jsonb(c) then
    raise exception 'Zbritja kërkon aprovim të vlefshëm nga Drejtori.' using errcode='42501';
  end if;
  v_days:=atomx_hr_private.disciplinary_deduction_days(c.details);
  if v_days>0 then
    -- The case primary key is the idempotency boundary; never add a second deduction.
    insert into public.disciplinary_leave_deductions(case_id,event_id,employee_id,employee_name,days,approved_by,created_at)
    values(c.id,new.id,c.employee_id,c.employee_name,v_days,new.actor_id,new.created_at);
  end if;
  return new;
end $$;
revoke all on function atomx_hr_private.record_disciplinary_deduction() from public,anon,authenticated;
create trigger hr_event_disciplinary_deduction after insert on public.hr_case_events
for each row execute function atomx_hr_private.record_disciplinary_deduction();

notify pgrst,'reload schema';
commit;
