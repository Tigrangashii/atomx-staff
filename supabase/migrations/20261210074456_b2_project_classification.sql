-- Phase B2: project classification (7 business types) and objective <-> project links.
-- Additive only. Existing projects get 'internal_operations' flagged as unconfirmed.
begin;
set local lock_timeout = '5s';

alter table public.projects
  add column project_type text not null default 'internal_operations'
    constraint projects_type_check check (project_type in (
      'internal_saas','internal_rnd','client_software','maintenance_support',
      'strategic_partnership','internal_operations','marketing_campaign')),
  add column type_confirmed boolean not null default false;

-- The Director may still edit projects directly under RLS; classification is
-- changed only through the audited RPC.
create schema if not exists atomx_projects_private;
revoke all on schema atomx_projects_private from public, anon;
grant usage on schema atomx_projects_private to authenticated, service_role;

create function atomx_projects_private.guard_classification() returns trigger
language plpgsql set search_path = pg_catalog, public as $$
begin
  if current_user in ('authenticated','anon') and (
       (tg_op = 'INSERT' and (new.project_type <> 'internal_operations' or new.type_confirmed))
    or (tg_op = 'UPDATE' and (new.project_type is distinct from old.project_type
                              or new.type_confirmed is distinct from old.type_confirmed))
  ) then
    raise exception 'Lloji i projektit ndryshohet vetëm nga paneli i klasifikimit.'
      using errcode = '42501';
  end if;
  return new;
end $$;
revoke all on function atomx_projects_private.guard_classification() from public, anon;
grant execute on function atomx_projects_private.guard_classification() to authenticated, service_role;

create trigger projects_guard_classification
before insert or update on public.projects
for each row execute function atomx_projects_private.guard_classification();

create table public.objective_project_links (
  objective_id uuid not null references public.objectives(id) on delete cascade,
  project_id uuid not null references public.projects(id) on delete cascade,
  contribution_note text check (char_length(contribution_note) <= 1000),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (objective_id, project_id)
);
create index objective_project_links_project_idx on public.objective_project_links(project_id);
create index objective_project_links_creator_idx on public.objective_project_links(created_by);

alter table public.objective_project_links enable row level security;
revoke all on public.objective_project_links from anon, authenticated;
grant select on public.objective_project_links to authenticated;
grant all on public.objective_project_links to service_role;
create policy objective_project_links_read on public.objective_project_links
  for select to authenticated
  using (atomx_okr_private.can_read_objective(objective_id));

create function public.project_set_type(p_actor uuid, p_project uuid, p_type text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.projects; v_row public.projects;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  if p_type is null or p_type not in (
      'internal_saas','internal_rnd','client_software','maintenance_support',
      'strategic_partnership','internal_operations','marketing_campaign') then
    raise exception 'Zgjidh llojin e projektit.' using errcode = '22023';
  end if;
  select * into v_old from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  update public.projects set project_type = p_type, type_confirmed = true
    where id = p_project returning * into v_row;
  perform atomx_okr_private.log_event('project', p_project, 'classified', p_actor, v_name, null,
    jsonb_build_object('from', v_old.project_type, 'to', p_type));
  return jsonb_build_object('id', v_row.id, 'project_type', v_row.project_type,
    'type_confirmed', v_row.type_confirmed);
end $$;

create function public.project_link_objective(
  p_actor uuid, p_project uuid, p_objective uuid, p_note text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_status text; v_row public.objective_project_links;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.projects where id = p_project for share;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  select status into v_status from public.objectives where id = p_objective for share;
  if not found then raise exception 'Objektivi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_status not in ('draft','active') then
    raise exception 'Lidhet vetëm objektiv draft ose aktiv.' using errcode = '22023';
  end if;
  insert into public.objective_project_links (objective_id, project_id, contribution_note, created_by)
  values (p_objective, p_project,
          atomx_okr_private.clean_text(p_note, 0, 1000, 'Shënimi'), p_actor)
  on conflict (objective_id, project_id)
    do update set contribution_note = excluded.contribution_note
  returning * into v_row;
  perform atomx_okr_private.log_event('objective', p_objective, 'project_linked', p_actor, v_name,
    null, jsonb_build_object('project_id', p_project));
  return to_jsonb(v_row);
end $$;

create function public.project_unlink_objective(p_actor uuid, p_project uuid, p_objective uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  delete from public.objective_project_links
    where project_id = p_project and objective_id = p_objective;
  if not found then raise exception 'Lidhja nuk u gjet.' using errcode = 'P0002'; end if;
  perform atomx_okr_private.log_event('objective', p_objective, 'project_unlinked', p_actor, v_name,
    null, jsonb_build_object('project_id', p_project));
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.project_set_type(uuid,uuid,text) from public, anon, authenticated;
revoke all on function public.project_link_objective(uuid,uuid,uuid,text) from public, anon, authenticated;
revoke all on function public.project_unlink_objective(uuid,uuid,uuid) from public, anon, authenticated;
grant execute on function public.project_set_type(uuid,uuid,text) to service_role;
grant execute on function public.project_link_objective(uuid,uuid,uuid,text) to service_role;
grant execute on function public.project_unlink_objective(uuid,uuid,uuid) to service_role;

notify pgrst, 'reload schema';
commit;
