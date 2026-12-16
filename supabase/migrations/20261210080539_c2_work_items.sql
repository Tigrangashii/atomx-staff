begin;
set local lock_timeout = '5s';

-- Phase C2: one work_items table (epic/feature/task/subtask), category workflows,
-- acceptance criteria, dependencies and comments. Additive only.
create table public.work_workflows (
  code text primary key,
  statuses text[] not null
);
create table public.work_categories (
  code text primary key,
  label text not null,
  workflow_code text not null references public.work_workflows(code),
  position integer not null
);
create index work_categories_workflow_idx on public.work_categories(workflow_code);

insert into public.work_workflows (code, statuses) values
  ('engineering', array['backlog','ready','in_progress','code_review','qa','approval','ready_for_release','deployed','done']),
  ('standard', array['backlog','ready','in_progress','review','done']);
insert into public.work_categories (code, label, workflow_code, position) values
  ('development','Zhvillim','engineering',1),
  ('design','Dizajn','standard',2),
  ('research','Hulumtim','standard',3),
  ('quality_assurance','Sigurim cilësie','engineering',4),
  ('security','Siguri','engineering',5),
  ('devops','DevOps','engineering',6),
  ('bug','Gabim (bug)','engineering',7),
  ('marketing','Marketing','standard',8),
  ('sales','Shitje','standard',9),
  ('finance','Financa','standard',10),
  ('administration','Administratë','standard',11),
  ('customer_support','Mbështetje klientësh','standard',12),
  ('documentation','Dokumentim','standard',13),
  ('strategic','Aktivitet strategjik','standard',14);

create table public.work_items (
  id uuid primary key default gen_random_uuid(),
  number bigint generated always as identity unique,
  project_id uuid not null references public.projects(id) on delete cascade,
  parent_id uuid references public.work_items(id) on delete cascade,
  milestone_id uuid references public.milestones(id) on delete set null,
  item_type text not null check (item_type in ('epic','feature','task','subtask')),
  category text not null references public.work_categories(code),
  priority text not null default 'medium' check (priority in ('low','medium','high','urgent')),
  title text not null check (char_length(title) between 2 and 200),
  description text check (char_length(description) <= 4000),
  status text not null default 'backlog',
  assignee_id uuid references public.profiles(id) on delete set null,
  reviewer_id uuid references public.profiles(id) on delete set null,
  estimated_hours numeric(8,2) check (estimated_hours >= 0),
  actual_hours numeric(8,2) check (actual_hours >= 0),
  remaining_hours numeric(8,2) check (remaining_hours >= 0),
  planned_start date,
  due_date date,
  blocked_reason text,
  blocker_owner_id uuid references public.profiles(id) on delete set null,
  github_url text check (github_url is null or (github_url like 'https://github.com/%' and char_length(github_url) <= 500)),
  evidence_note text,
  completed_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  revision integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (due_date is null or planned_start is null or due_date >= planned_start)
);
create index work_items_project_idx on public.work_items(project_id, status);
create index work_items_parent_idx on public.work_items(parent_id);
create index work_items_milestone_idx on public.work_items(milestone_id);
create index work_items_assignee_idx on public.work_items(assignee_id, due_date);
create index work_items_reviewer_idx on public.work_items(reviewer_id);
create index work_items_blocker_idx on public.work_items(blocker_owner_id);
create index work_items_creator_idx on public.work_items(created_by);
create index work_items_category_idx on public.work_items(category);

create table public.work_item_dependencies (
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  depends_on_id uuid not null references public.work_items(id) on delete cascade,
  primary key (work_item_id, depends_on_id),
  check (work_item_id <> depends_on_id)
);
create index work_item_dependencies_on_idx on public.work_item_dependencies(depends_on_id);

create table public.work_item_criteria (
  id uuid primary key default gen_random_uuid(),
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  title text not null check (char_length(title) between 2 and 300),
  mandatory boolean not null default true,
  met boolean not null default false,
  met_by uuid references public.profiles(id) on delete set null,
  met_at timestamptz,
  created_at timestamptz not null default now()
);
create index work_item_criteria_item_idx on public.work_item_criteria(work_item_id);
create index work_item_criteria_met_by_idx on public.work_item_criteria(met_by);

create table public.work_item_comments (
  id uuid primary key default gen_random_uuid(),
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  author_id uuid references public.profiles(id) on delete set null,
  author_name text not null,
  body text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now()
);
create index work_item_comments_item_idx on public.work_item_comments(work_item_id, created_at);
create index work_item_comments_author_idx on public.work_item_comments(author_id);

alter table public.work_workflows enable row level security;
alter table public.work_categories enable row level security;
alter table public.work_items enable row level security;
alter table public.work_item_dependencies enable row level security;
alter table public.work_item_criteria enable row level security;
alter table public.work_item_comments enable row level security;
revoke all on public.work_workflows, public.work_categories, public.work_items, public.work_item_dependencies,
  public.work_item_criteria, public.work_item_comments from anon, authenticated;
grant select on public.work_workflows, public.work_categories, public.work_items, public.work_item_dependencies,
  public.work_item_criteria, public.work_item_comments to authenticated;
grant all on public.work_workflows, public.work_categories, public.work_items, public.work_item_dependencies,
  public.work_item_criteria, public.work_item_comments to service_role;

create policy work_workflows_read on public.work_workflows for select to authenticated
  using (atomx_okr_private.is_active_staff());
create policy work_categories_read on public.work_categories for select to authenticated
  using (atomx_okr_private.is_active_staff());
create policy work_items_read on public.work_items for select to authenticated
  using (atomx_projects_private.can_read_project(project_id));
create policy work_item_dependencies_read on public.work_item_dependencies for select to authenticated
  using (exists (select 1 from public.work_items w where w.id = work_item_id
                 and atomx_projects_private.can_read_project(w.project_id)));
create policy work_item_criteria_read on public.work_item_criteria for select to authenticated
  using (exists (select 1 from public.work_items w where w.id = work_item_id
                 and atomx_projects_private.can_read_project(w.project_id)));
create policy work_item_comments_read on public.work_item_comments for select to authenticated
  using (exists (select 1 from public.work_items w where w.id = work_item_id
                 and atomx_projects_private.can_read_project(w.project_id)));

-- Active member of the project (Director and HR count as members).
create function atomx_projects_private.is_member(p_project uuid, p_user uuid) returns boolean
language sql stable set search_path = pg_catalog, public as $$
  select exists (
    select 1 from public.profiles p where p.id = p_user and p.is_active and (
      p.role in ('owner','manager')
      or exists (select 1 from public.project_assignments a
                 where a.project_id = p_project and a.user_id = p.id)))
$$;
revoke all on function atomx_projects_private.is_member(uuid,uuid) from public, anon, authenticated;
grant execute on function atomx_projects_private.is_member(uuid,uuid) to service_role;

-- Returns the actor's role on an item: director, assignee, reviewer or member.
create function atomx_projects_private.work_role(p_item public.work_items, p_actor uuid) returns text
language plpgsql stable set search_path = pg_catalog, public as $$
declare v_role text;
begin
  select role::text into v_role from public.profiles where id = p_actor and is_active;
  if v_role = 'owner' then return 'director'; end if;
  if v_role is null or not atomx_projects_private.is_member(p_item.project_id, p_actor) then
    raise exception 'Nuk ke qasje në këtë detyrë.' using errcode = '42501';
  end if;
  if p_item.reviewer_id = p_actor then return 'reviewer'; end if;
  if p_item.assignee_id = p_actor then return 'assignee'; end if;
  return 'member';
end $$;
revoke all on function atomx_projects_private.work_role(public.work_items,uuid) from public, anon, authenticated;
grant execute on function atomx_projects_private.work_role(public.work_items,uuid) to service_role;

create function public.work_save_item(
  p_actor uuid, p_project uuid, p_id uuid, p_expected_revision integer, p_data jsonb
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_old public.work_items; v_row public.work_items;
        v_type text := p_data->>'item_type';
        v_parent uuid := (p_data->>'parent_id')::uuid;
        v_milestone uuid := (p_data->>'milestone_id')::uuid;
        v_assignee uuid := (p_data->>'assignee_id')::uuid;
        v_reviewer uuid := (p_data->>'reviewer_id')::uuid;
        v_category text := p_data->>'category';
        v_deps uuid[]; v_parent_type text; v_rank text[] := array['epic','feature','task','subtask'];
        v_statuses text[];
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  -- serialises hierarchy and dependency changes inside one project
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  if p_id is not null then
    select * into v_old from public.work_items where id = p_id and project_id = p_project for update;
    if not found then raise exception 'Detyra nuk u gjet.' using errcode = 'P0002'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'Detyra është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
    end if;
  end if;
  if v_type is null or not (v_type = any(v_rank)) then
    raise exception 'Zgjidh llojin e punës.' using errcode = '22023';
  end if;
  select w.statuses into v_statuses from public.work_categories c
    join public.work_workflows w on w.code = c.workflow_code where c.code = v_category;
  if v_statuses is null then raise exception 'Zgjidh kategorinë.' using errcode = '22023'; end if;
  if p_id is not null and v_old.status <> 'cancelled' and not (v_old.status = any(v_statuses)) then
    raise exception 'Kategoria e re ka workflow tjetër që nuk e ka statusin aktual.' using errcode = '22023';
  end if;
  if v_parent is not null then
    select item_type into v_parent_type from public.work_items where id = v_parent and project_id = p_project;
    if v_parent_type is null or v_parent = p_id then
      raise exception 'Prindi duhet të jetë në të njëjtin projekt.' using errcode = '22023';
    end if;
    if array_position(v_rank, v_parent_type) >= array_position(v_rank, v_type) then
      raise exception 'Hierarkia lejohet: Epic → Feature → Detyrë → Nëndetyrë.' using errcode = '22023';
    end if;
  end if;
  if v_type = 'subtask' and coalesce(v_parent_type, '') <> 'task' then
    raise exception 'Nëndetyra duhet të ketë një detyrë si prind.' using errcode = '22023';
  end if;
  if p_id is not null and exists (select 1 from public.work_items c where c.parent_id = p_id
      and (array_position(v_rank, c.item_type) <= array_position(v_rank, v_type)
           or (c.item_type = 'subtask' and v_type <> 'task'))) then
    raise exception 'Lloji i ri nuk përputhet me nënpunët ekzistuese.' using errcode = '22023';
  end if;
  if v_milestone is not null and not exists (
    select 1 from public.milestones where id = v_milestone and project_id = p_project) then
    raise exception 'Milestone nuk i përket këtij projekti.' using errcode = '22023';
  end if;
  if (v_assignee is not null and not atomx_projects_private.is_member(p_project, v_assignee))
     or (v_reviewer is not null and not atomx_projects_private.is_member(p_project, v_reviewer)) then
    raise exception 'Përgjegjësi dhe shqyrtuesi duhet të jenë anëtarë aktivë të projektit.' using errcode = '22023';
  end if;
  if v_assignee is not null and v_assignee = v_reviewer then
    raise exception 'Shqyrtuesi duhet të jetë person tjetër nga përgjegjësi.' using errcode = '22023';
  end if;
  select coalesce(array_agg(distinct value::uuid), '{}') into v_deps
    from jsonb_array_elements_text(coalesce(p_data->'depends_on', '[]'::jsonb));
  if (select count(*) from public.work_items where id = any(v_deps) and project_id = p_project) <> cardinality(v_deps) then
    raise exception 'Varësitë duhet të jenë në të njëjtin projekt.' using errcode = '22023';
  end if;
  if (p_data->>'planned_start')::date > (p_data->>'due_date')::date then
    raise exception 'Afati nuk mund të jetë para fillimit.' using errcode = '22023';
  end if;

  if p_id is null then
    insert into public.work_items (project_id, parent_id, milestone_id, item_type, category, priority,
      title, description, assignee_id, reviewer_id, estimated_hours, planned_start, due_date, created_by)
    values (p_project, v_parent, v_milestone, v_type, v_category, coalesce(p_data->>'priority', 'medium'),
      atomx_okr_private.clean_text(p_data->>'title', 2, 200, 'Titulli'),
      atomx_okr_private.clean_text(p_data->>'description', 0, 4000, 'Përshkrimi'),
      v_assignee, v_reviewer, (p_data->>'estimated_hours')::numeric,
      (p_data->>'planned_start')::date, (p_data->>'due_date')::date, p_actor)
    returning * into v_row;
  else
    update public.work_items set parent_id = v_parent, milestone_id = v_milestone, item_type = v_type,
      category = v_category, priority = coalesce(p_data->>'priority', 'medium'),
      title = atomx_okr_private.clean_text(p_data->>'title', 2, 200, 'Titulli'),
      description = atomx_okr_private.clean_text(p_data->>'description', 0, 4000, 'Përshkrimi'),
      assignee_id = v_assignee, reviewer_id = v_reviewer,
      estimated_hours = (p_data->>'estimated_hours')::numeric,
      planned_start = (p_data->>'planned_start')::date, due_date = (p_data->>'due_date')::date,
      revision = revision + 1, updated_at = now()
    where id = p_id returning * into v_row;
    delete from public.work_item_dependencies where work_item_id = p_id;
  end if;
  if v_row.id = any(v_deps) or exists (
    with recursive up(id) as (
      select unnest(v_deps)
      union
      select d.depends_on_id from public.work_item_dependencies d join up on d.work_item_id = up.id
    ) select 1 from up where id = v_row.id) then
    raise exception 'Varësitë nuk mund të formojnë rreth.' using errcode = '22023';
  end if;
  insert into public.work_item_dependencies (work_item_id, depends_on_id) select v_row.id, unnest(v_deps);

  if v_assignee is not null and v_assignee <> p_actor and v_assignee is distinct from v_old.assignee_id then
    insert into public.notifications (user_id, title, message)
    values (v_assignee, 'Detyrë e re', format('%s të caktoi: #%s %s', v_name, v_row.number, v_row.title));
  end if;
  perform atomx_okr_private.log_event('work_item', v_row.id,
    case when p_id is null then 'created' else 'updated' end, p_actor, v_name, null,
    jsonb_build_object('project_id', p_project));
  return to_jsonb(v_row);
end $$;

-- One step forward, any step back (with a reason), cancel/restore by the Director.
create function public.work_move_item(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_status text, p_note text
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_old public.work_items; v_row public.work_items; v_role text; v_name text;
        v_statuses text[]; v_from integer; v_to integer; v_note text; v_open integer;
begin
  select * into v_old from public.work_items where id = p_id;
  if not found then raise exception 'Detyra nuk u gjet.' using errcode = 'P0002'; end if;
  perform 1 from public.projects where id = v_old.project_id for update;
  select * into v_old from public.work_items where id = p_id for update;
  v_role := atomx_projects_private.work_role(v_old, p_actor);
  if v_role = 'member' then
    raise exception 'Vetëm përgjegjësi, shqyrtuesi ose Drejtori e ndryshojnë statusin.' using errcode = '42501';
  end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Detyra është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  select w.statuses into v_statuses from public.work_categories c
    join public.work_workflows w on w.code = c.workflow_code where c.code = v_old.category;
  v_note := atomx_okr_private.clean_text(p_note, 0, 2000, 'Shënimi');
  v_from := array_position(v_statuses, v_old.status);
  v_to := array_position(v_statuses, p_status);

  if p_status = 'cancelled' or v_old.status = 'cancelled' then
    if v_role <> 'director' then raise exception 'Vetëm Drejtori anulon ose rikthen detyra.' using errcode = '42501'; end if;
    if v_old.status = p_status or (v_old.status = 'cancelled' and p_status <> 'backlog') then
      raise exception 'Ky ndryshim statusi nuk lejohet.' using errcode = '22023';
    end if;
    if v_note is null then raise exception 'Shkruaj arsyen.' using errcode = '22023'; end if;
  else
    if v_to is null or v_to = v_from or v_to > v_from + 1 then
      raise exception 'Detyra kalon vetëm në hapin e radhës të workflow-it.' using errcode = '22023';
    end if;
    if v_to < v_from then
      if v_note is null then raise exception 'Shkruaj pse po kthehet mbrapa.' using errcode = '22023'; end if;
      if v_old.status = 'done' and v_role = 'assignee' and v_old.reviewer_id is not null then
        raise exception 'Rihapjen e bën shqyrtuesi ose Drejtori.' using errcode = '42501';
      end if;
    else
      if v_old.blocked_reason is not null then
        raise exception 'Detyra është e bllokuar. Hiqe bllokimin së pari.' using errcode = '22023';
      end if;
      if v_role = 'assignee' and v_old.reviewer_id is not null
         and (v_old.status in ('review','approval') or p_status = 'done') then
        raise exception 'Këtë hap e aprovon shqyrtuesi ose Drejtori.' using errcode = '42501';
      end if;
    end if;
  end if;

  if p_status = 'done' then
    select count(*) into v_open from public.work_item_criteria where work_item_id = p_id and mandatory and not met;
    if v_open > 0 then raise exception 'Nuk përfundohet: % kritere të detyrueshme pa u plotësuar.', v_open using errcode = '22023'; end if;
    select count(*) into v_open from public.work_item_dependencies d join public.work_items w on w.id = d.depends_on_id
      where d.work_item_id = p_id and w.status not in ('done','cancelled');
    if v_open > 0 then raise exception 'Nuk përfundohet: % varësi ende të hapura.', v_open using errcode = '22023'; end if;
    select count(*) into v_open from public.work_items where parent_id = p_id and status not in ('done','cancelled');
    if v_open > 0 then raise exception 'Nuk përfundohet: % nënpunë ende të hapura.', v_open using errcode = '22023'; end if;
    if v_note is null then raise exception 'Shkruaj evidencën e verifikimit.' using errcode = '22023'; end if;
  end if;

  update public.work_items set status = p_status,
    evidence_note = case when p_status = 'done' then v_note else null end,
    completed_at = case when p_status = 'done' then now() else null end,
    blocked_reason = case when p_status in ('done','cancelled') then null else blocked_reason end,
    blocker_owner_id = case when p_status in ('done','cancelled') then null else blocker_owner_id end,
    revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_row;

  select coalesce(nullif(btrim(full_name), ''), 'Përdoruesi') into v_name from public.profiles where id = p_actor;
  if p_status in ('code_review','review','approval') and v_old.reviewer_id is not null and v_old.reviewer_id <> p_actor then
    insert into public.notifications (user_id, title, message)
    values (v_old.reviewer_id, 'Detyrë për shqyrtim', format('#%s %s pret shqyrtimin tënd.', v_row.number, v_row.title));
  end if;
  perform atomx_okr_private.log_event('work_item', p_id, 'status_' || p_status, p_actor, v_name, v_note,
    jsonb_build_object('from', v_old.status));
  return to_jsonb(v_row);
end $$;

-- Hours, blocker and GitHub reference, reported by the people doing the work.
create function public.work_update_progress(
  p_actor uuid, p_id uuid, p_expected_revision integer, p_data jsonb
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_old public.work_items; v_row public.work_items; v_name text;
        v_blocked text; v_blocker uuid := (p_data->>'blocker_owner_id')::uuid;
        v_url text := nullif(btrim(p_data->>'github_url'), '');
        v_actual numeric := (p_data->>'actual_hours')::numeric;
        v_remaining numeric := (p_data->>'remaining_hours')::numeric;
begin
  select * into v_old from public.work_items where id = p_id for update;
  if not found then raise exception 'Detyra nuk u gjet.' using errcode = 'P0002'; end if;
  if atomx_projects_private.work_role(v_old, p_actor) = 'member' then
    raise exception 'Vetëm përgjegjësi, shqyrtuesi ose Drejtori.' using errcode = '42501';
  end if;
  if v_old.revision <> p_expected_revision then
    raise exception 'Detyra është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  v_blocked := atomx_okr_private.clean_text(p_data->>'blocked_reason', 0, 1000, 'Arsyeja e bllokimit');
  if v_blocked is not null and v_old.status in ('done','cancelled') then
    raise exception 'Detyra e mbyllur nuk bllokohet.' using errcode = '22023';
  end if;
  if v_blocked is not null and (v_blocker is null or not atomx_projects_private.is_member(v_old.project_id, v_blocker)) then
    raise exception 'Zgjidh kush do ta zgjidhë bllokimin.' using errcode = '22023';
  end if;
  if v_actual < 0 or v_remaining < 0 then raise exception 'Orët nuk mund të jenë negative.' using errcode = '22023'; end if;
  if v_url is not null and (v_url not like 'https://github.com/%' or char_length(v_url) > 500) then
    raise exception 'Lidhja duhet të jetë nga https://github.com/' using errcode = '22023';
  end if;
  update public.work_items set actual_hours = v_actual, remaining_hours = v_remaining,
    blocked_reason = v_blocked, blocker_owner_id = case when v_blocked is null then null else v_blocker end,
    github_url = v_url, revision = revision + 1, updated_at = now()
  where id = p_id returning * into v_row;
  select coalesce(nullif(btrim(full_name), ''), 'Përdoruesi') into v_name from public.profiles where id = p_actor;
  if v_blocked is not null and v_old.blocked_reason is null and v_blocker <> p_actor then
    insert into public.notifications (user_id, title, message)
    values (v_blocker, 'Detyrë e bllokuar', format('#%s %s: %s', v_row.number, v_row.title, v_blocked));
  end if;
  perform atomx_okr_private.log_event('work_item', p_id,
    case when v_blocked is not null and v_old.blocked_reason is null then 'blocked'
         when v_blocked is null and v_old.blocked_reason is not null then 'unblocked'
         else 'progress' end,
    p_actor, v_name, v_blocked, jsonb_build_object('actual', v_actual, 'remaining', v_remaining));
  return to_jsonb(v_row);
end $$;

-- p_criterion null: add (Director). Otherwise mark met/unmet.
create function public.work_set_criterion(
  p_actor uuid, p_item uuid, p_criterion uuid, p_title text, p_mandatory boolean, p_met boolean
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_item public.work_items; v_row public.work_item_criteria; v_role text; v_name text;
begin
  select * into v_item from public.work_items where id = p_item for update;
  if not found then raise exception 'Detyra nuk u gjet.' using errcode = 'P0002'; end if;
  v_role := atomx_projects_private.work_role(v_item, p_actor);
  if v_item.status in ('done','cancelled') then
    raise exception 'Rihape detyrën para se të ndryshosh kriteret.' using errcode = '22023';
  end if;
  select coalesce(nullif(btrim(full_name), ''), 'Përdoruesi') into v_name from public.profiles where id = p_actor;
  if p_criterion is null then
    if v_role <> 'director' then raise exception 'Kriteret i shton Drejtori.' using errcode = '42501'; end if;
    insert into public.work_item_criteria (work_item_id, title, mandatory)
    values (p_item, atomx_okr_private.clean_text(p_title, 2, 300, 'Kriteri'), coalesce(p_mandatory, true))
    returning * into v_row;
  else
    if v_role = 'member' then raise exception 'Vetëm përgjegjësi, shqyrtuesi ose Drejtori.' using errcode = '42501'; end if;
    if p_met is null then raise exception 'Zgjidh gjendjen.' using errcode = '22023'; end if;
    update public.work_item_criteria set met = p_met,
      met_by = case when p_met then p_actor end, met_at = case when p_met then now() end
    where id = p_criterion and work_item_id = p_item returning * into v_row;
    if not found then raise exception 'Kriteri nuk u gjet.' using errcode = 'P0002'; end if;
  end if;
  perform atomx_okr_private.log_event('work_item', p_item,
    case when p_criterion is null then 'criterion_added' when p_met then 'criterion_met' else 'criterion_unmet' end,
    p_actor, v_name, null, jsonb_build_object('title', v_row.title));
  return to_jsonb(v_row);
end $$;

create function public.work_add_comment(p_actor uuid, p_item uuid, p_body text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_item public.work_items; v_row public.work_item_comments; v_name text;
begin
  select * into v_item from public.work_items where id = p_item for share;
  if not found then raise exception 'Detyra nuk u gjet.' using errcode = 'P0002'; end if;
  perform atomx_projects_private.work_role(v_item, p_actor);
  select coalesce(nullif(btrim(full_name), ''), 'Përdoruesi') into v_name from public.profiles where id = p_actor;
  insert into public.work_item_comments (work_item_id, author_id, author_name, body)
  values (p_item, p_actor, v_name, atomx_okr_private.clean_text(p_body, 1, 4000, 'Komenti'))
  returning * into v_row;
  insert into public.notifications (user_id, title, message)
  select u, 'Koment i ri', format('%s komentoi te #%s %s', v_name, v_item.number, v_item.title)
  from unnest(array[v_item.assignee_id, v_item.reviewer_id]) as u
  where u is not null and u <> p_actor
  group by u;
  return to_jsonb(v_row);
end $$;

revoke all on function public.work_save_item(uuid,uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.work_move_item(uuid,uuid,integer,text,text) from public, anon, authenticated;
revoke all on function public.work_update_progress(uuid,uuid,integer,jsonb) from public, anon, authenticated;
revoke all on function public.work_set_criterion(uuid,uuid,uuid,text,boolean,boolean) from public, anon, authenticated;
revoke all on function public.work_add_comment(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.work_save_item(uuid,uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.work_move_item(uuid,uuid,integer,text,text) to service_role;
grant execute on function public.work_update_progress(uuid,uuid,integer,jsonb) to service_role;
grant execute on function public.work_set_criterion(uuid,uuid,uuid,text,boolean,boolean) to service_role;
grant execute on function public.work_add_comment(uuid,uuid,text) to service_role;

notify pgrst, 'reload schema';
commit;
