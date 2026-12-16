begin;
set local lock_timeout = '5s';

-- Confidential monthly employment cost (Director only) and skills a project needs. Additive.
create table public.employee_costs (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  monthly_cost numeric(18,2) not null check (monthly_cost > 0),
  currency text not null check (currency in ('EUR','CHF','USD')),
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);
create index employee_costs_updater_idx on public.employee_costs(updated_by);

create table public.project_skill_needs (
  project_id uuid not null references public.projects(id) on delete cascade,
  skill_id uuid not null references public.skills(id) on delete cascade,
  min_level smallint not null check (min_level between 1 and 5),
  primary key (project_id, skill_id)
);
create index project_skill_needs_skill_idx on public.project_skill_needs(skill_id);

alter table public.employee_costs enable row level security;
alter table public.project_skill_needs enable row level security;
revoke all on public.employee_costs, public.project_skill_needs from anon, authenticated;
grant select on public.employee_costs, public.project_skill_needs to authenticated;
grant all on public.employee_costs, public.project_skill_needs to service_role;
create policy employee_costs_read on public.employee_costs for select to authenticated
  using (atomx_okr_private.is_active_owner());
create policy project_skill_needs_read on public.project_skill_needs for select to authenticated
  using (atomx_projects_private.can_read_project(project_id));

-- p_cost null removes the record. The audit entry never stores the amount.
create function public.capacity_set_cost(p_actor uuid, p_profile uuid, p_cost numeric, p_currency text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.profiles where id = p_profile and is_active for share;
  if not found then raise exception 'Punonjësi nuk u gjet.' using errcode = 'P0002'; end if;
  if p_cost is null then
    delete from public.employee_costs where profile_id = p_profile;
  else
    if p_cost <= 0 or p_cost > 1000000 then raise exception 'Shuma nuk është e vlefshme.' using errcode = '22023'; end if;
    if p_currency is null or p_currency not in ('EUR','CHF','USD') then raise exception 'Zgjidh monedhën.' using errcode = '22023'; end if;
    insert into public.employee_costs (profile_id, monthly_cost, currency, updated_by)
    values (p_profile, p_cost, p_currency, p_actor)
    on conflict (profile_id) do update set monthly_cost = excluded.monthly_cost, currency = excluded.currency,
      updated_by = p_actor, updated_at = now();
  end if;
  perform atomx_okr_private.log_event('profile', p_profile,
    case when p_cost is null then 'cost_removed' else 'cost_updated' end, p_actor, v_name, null, '{}');
  return jsonb_build_object('ok', true);
end $$;

-- p_level null removes the need.
create function public.capacity_set_skill_need(p_actor uuid, p_project uuid, p_skill text, p_level smallint)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_skill text; v_id uuid;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  v_skill := atomx_okr_private.clean_text(p_skill, 2, 80, 'Aftësia');
  select id into v_id from public.skills where lower(name) = lower(v_skill);
  if p_level is null then
    delete from public.project_skill_needs where project_id = p_project and skill_id = v_id;
  else
    if p_level < 1 or p_level > 5 then raise exception 'Niveli është 1 deri 5.' using errcode = '22023'; end if;
    if v_id is null then insert into public.skills (name) values (v_skill) returning id into v_id; end if;
    insert into public.project_skill_needs (project_id, skill_id, min_level) values (p_project, v_id, p_level)
    on conflict (project_id, skill_id) do update set min_level = excluded.min_level;
  end if;
  perform atomx_okr_private.log_event('project', p_project, 'skill_need_updated', p_actor, v_name, null,
    jsonb_build_object('skill', v_skill, 'level', p_level));
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.capacity_set_cost(uuid,uuid,numeric,text) from public, anon, authenticated;
revoke all on function public.capacity_set_skill_need(uuid,uuid,text,smallint) from public, anon, authenticated;
grant execute on function public.capacity_set_cost(uuid,uuid,numeric,text) to service_role;
grant execute on function public.capacity_set_skill_need(uuid,uuid,text,smallint) to service_role;

notify pgrst, 'reload schema';
commit;
