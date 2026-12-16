begin;
set local lock_timeout = '5s';

-- Task templates, managed and used by the Director. Additive only.
create table public.work_templates (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 200),
  category text not null references public.work_categories(code),
  priority text not null check (priority in ('low','medium','high','urgent')),
  description text check (char_length(description) <= 4000),
  estimated_hours numeric(8,2) check (estimated_hours >= 0),
  -- [{title, mandatory}]
  criteria jsonb not null default '[]'::jsonb,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index work_templates_name_idx on public.work_templates (lower(name));
create index work_templates_category_idx on public.work_templates (category);
create index work_templates_creator_idx on public.work_templates (created_by);
alter table public.work_templates enable row level security;
revoke all on public.work_templates from anon, authenticated;
grant select on public.work_templates to authenticated;
grant all on public.work_templates to service_role;
create policy work_templates_read on public.work_templates for select to authenticated
  using (atomx_okr_private.is_active_owner());

create function public.work_save_template(p_actor uuid, p_item uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_item public.work_items; v_row public.work_templates;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_item from public.work_items where id = p_item for share;
  if not found then raise exception 'Detyra nuk u gjet.' using errcode = 'P0002'; end if;
  if exists (select 1 from public.work_templates where lower(name) = lower(v_item.title)) then
    raise exception 'Ky shabllon ekziston tashmë.' using errcode = 'PT409';
  end if;
  insert into public.work_templates (name, category, priority, description, estimated_hours, criteria, created_by)
  values (v_item.title, v_item.category, v_item.priority, v_item.description, v_item.estimated_hours,
    coalesce((select jsonb_agg(jsonb_build_object('title', c.title, 'mandatory', c.mandatory) order by c.created_at)
              from public.work_item_criteria c where c.work_item_id = p_item), '[]'::jsonb), p_actor)
  returning * into v_row;
  perform atomx_okr_private.log_event('work_template', v_row.id, 'created', p_actor, v_name, null,
    jsonb_build_object('name', v_row.name));
  return to_jsonb(v_row);
end $$;

create function public.work_delete_template(p_actor uuid, p_id uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.work_templates;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  delete from public.work_templates where id = p_id returning * into v_row;
  if not found then raise exception 'Shablloni nuk u gjet.' using errcode = 'P0002'; end if;
  perform atomx_okr_private.log_event('work_template', p_id, 'deleted', p_actor, v_name, null,
    jsonb_build_object('name', v_row.name));
  return jsonb_build_object('ok', true);
end $$;

-- A new backlog task without assignee or dates; the Director fills those in.
create function public.work_create_from_template(p_actor uuid, p_project uuid, p_template uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_t public.work_templates; v_row public.work_items;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  select * into v_t from public.work_templates where id = p_template;
  if not found then raise exception 'Shablloni nuk u gjet.' using errcode = 'P0002'; end if;
  insert into public.work_items (project_id, item_type, category, priority, title, description, estimated_hours, created_by)
  values (p_project, 'task', v_t.category, v_t.priority, v_t.name, v_t.description, v_t.estimated_hours, p_actor)
  returning * into v_row;
  insert into public.work_item_criteria (work_item_id, title, mandatory, created_at)
  select v_row.id, c.value->>'title', coalesce((c.value->>'mandatory')::boolean, true),
         clock_timestamp() + make_interval(secs => c.ordinality * 0.001)
  from jsonb_array_elements(v_t.criteria) with ordinality c;
  perform atomx_okr_private.log_event('work_item', v_row.id, 'created', p_actor, v_name, null,
    jsonb_build_object('project_id', p_project, 'template_id', p_template));
  return to_jsonb(v_row);
end $$;

revoke all on function public.work_save_template(uuid,uuid) from public, anon, authenticated;
revoke all on function public.work_delete_template(uuid,uuid) from public, anon, authenticated;
revoke all on function public.work_create_from_template(uuid,uuid,uuid) from public, anon, authenticated;
grant execute on function public.work_save_template(uuid,uuid) to service_role;
grant execute on function public.work_delete_template(uuid,uuid) to service_role;
grant execute on function public.work_create_from_template(uuid,uuid,uuid) to service_role;

notify pgrst, 'reload schema';
commit;
