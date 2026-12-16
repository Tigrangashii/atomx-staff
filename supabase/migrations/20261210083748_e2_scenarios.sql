begin;
set local lock_timeout = '5s';

-- Phase E2: saved simulation assumptions (Director only). Results are computed, never stored.
create table public.finance_scenarios (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 120),
  project_id uuid references public.projects(id) on delete set null,
  currency text not null check (currency in ('EUR','CHF','USD')),
  horizon smallint not null check (horizon in (12,24,36,60)),
  assumptions jsonb not null,
  variants jsonb not null,
  archived boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index finance_scenarios_project_idx on public.finance_scenarios(project_id);
create index finance_scenarios_creator_idx on public.finance_scenarios(created_by);

alter table public.finance_scenarios enable row level security;
revoke all on public.finance_scenarios from anon, authenticated;
grant select on public.finance_scenarios to authenticated;
grant all on public.finance_scenarios to service_role;
create policy finance_scenarios_read on public.finance_scenarios for select to authenticated
  using (atomx_okr_private.is_active_owner());

create function public.finance_save_scenario(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.finance_scenarios; v_row public.finance_scenarios;
        v_title text; v_project uuid := (p_data->>'project_id')::uuid;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  v_title := atomx_okr_private.clean_text(p_data->>'name', 2, 120, 'Emri i skenarit');
  if v_project is not null and not exists (select 1 from public.projects where id = v_project) then
    raise exception 'Projekti nuk u gjet.' using errcode = 'P0002';
  end if;
  if jsonb_typeof(p_data->'assumptions') is distinct from 'object'
     or jsonb_typeof(p_data->'variants') is distinct from 'object'
     or pg_column_size(p_data) > 20000 then
    raise exception 'Supozimet nuk janë të vlefshme.' using errcode = '22023';
  end if;
  if p_id is null then
    insert into public.finance_scenarios (name, project_id, currency, horizon, assumptions, variants, created_by)
    values (v_title, v_project, p_data->>'currency', (p_data->>'horizon')::smallint,
      p_data->'assumptions', p_data->'variants', p_actor)
    returning * into v_row;
  else
    select * into v_old from public.finance_scenarios where id = p_id and not archived for update;
    if not found then raise exception 'Skenari nuk u gjet.' using errcode = 'P0002'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Skenari është ndryshuar. Rifresko faqen.' using errcode = 'PT409';
    end if;
    update public.finance_scenarios set name = v_title, project_id = v_project,
      currency = p_data->>'currency', horizon = (p_data->>'horizon')::smallint,
      assumptions = p_data->'assumptions', variants = p_data->'variants',
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
  end if;
  perform atomx_okr_private.log_event('finance_scenario', v_row.id,
    case when p_id is null then 'created' else 'updated' end, p_actor, v_name, null,
    jsonb_build_object('before', case when p_id is null then null else v_old.assumptions end,
                       'after', v_row.assumptions));
  return to_jsonb(v_row);
end $$;

create function public.finance_archive_scenario(p_actor uuid, p_id uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  update public.finance_scenarios set archived = true, revision = revision + 1, updated_at = now()
    where id = p_id and not archived;
  if not found then raise exception 'Skenari nuk u gjet.' using errcode = 'P0002'; end if;
  perform atomx_okr_private.log_event('finance_scenario', p_id, 'archived', p_actor, v_name, null, '{}');
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.finance_save_scenario(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.finance_archive_scenario(uuid,uuid) from public, anon, authenticated;
grant execute on function public.finance_save_scenario(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.finance_archive_scenario(uuid,uuid) to service_role;

notify pgrst, 'reload schema';
commit;
