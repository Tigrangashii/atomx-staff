begin;
set local lock_timeout = '5s';

-- Task attachments, recurring tasks and bulk assignment. Additive only.

-- 1) Attachments. The bucket is private and has no storage policies: only the
--    server (service role) can read or write it, after checking the task.
insert into storage.buckets (id, name, public, file_size_limit)
values ('work-attachments', 'work-attachments', false, 4194304)
on conflict (id) do nothing;

create table public.work_item_attachments (
  id uuid primary key,
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  file_name text not null check (char_length(file_name) between 1 and 200),
  storage_path text not null unique,
  mime text not null,
  size_bytes integer not null check (size_bytes between 1 and 4194304),
  uploaded_by uuid references public.profiles(id) on delete set null,
  uploader_name text not null,
  created_at timestamptz not null default now()
);
create index work_item_attachments_item_idx on public.work_item_attachments(work_item_id, created_at);
create index work_item_attachments_uploader_idx on public.work_item_attachments(uploaded_by);
alter table public.work_item_attachments enable row level security;
revoke all on public.work_item_attachments from anon, authenticated;
grant select on public.work_item_attachments to authenticated;
grant all on public.work_item_attachments to service_role;
create policy work_item_attachments_read on public.work_item_attachments for select to authenticated
  using (exists (select 1 from public.work_items w where w.id = work_item_id
                 and atomx_projects_private.can_read_project(w.project_id)));

create function public.work_add_attachment(
  p_actor uuid, p_item uuid, p_id uuid, p_name text, p_path text, p_mime text, p_size integer
) returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_item public.work_items; v_name text; v_row public.work_item_attachments;
begin
  select * into v_item from public.work_items where id = p_item for update;
  if not found then raise exception 'Detyra nuk u gjet.' using errcode = 'P0002'; end if;
  perform atomx_projects_private.work_role(v_item, p_actor);
  if (select count(*) from public.work_item_attachments where work_item_id = p_item) >= 20 then
    raise exception 'Një detyrë mban deri në 20 skedarë.' using errcode = '22023';
  end if;
  select coalesce(nullif(btrim(full_name), ''), 'Përdoruesi') into v_name from public.profiles where id = p_actor;
  insert into public.work_item_attachments
    (id, work_item_id, file_name, storage_path, mime, size_bytes, uploaded_by, uploader_name)
  values (p_id, p_item, atomx_okr_private.clean_text(p_name, 1, 200, 'Emri i skedarit'), p_path, p_mime, p_size, p_actor, v_name)
  returning * into v_row;
  perform atomx_okr_private.log_event('work_item', p_item, 'attachment_added', p_actor, v_name, null,
    jsonb_build_object('file', v_row.file_name));
  return to_jsonb(v_row);
end $$;

create function public.work_remove_attachment(p_actor uuid, p_item uuid, p_id uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_item public.work_items; v_row public.work_item_attachments; v_role text; v_name text;
begin
  select * into v_item from public.work_items where id = p_item for update;
  if not found then raise exception 'Detyra nuk u gjet.' using errcode = 'P0002'; end if;
  v_role := atomx_projects_private.work_role(v_item, p_actor);
  select * into v_row from public.work_item_attachments where id = p_id and work_item_id = p_item for update;
  if not found then raise exception 'Skedari nuk u gjet.' using errcode = 'P0002'; end if;
  if v_role <> 'director' and v_row.uploaded_by is distinct from p_actor then
    raise exception 'Skedarin e fshin ai që e ngarkoi ose Drejtori.' using errcode = '42501';
  end if;
  delete from public.work_item_attachments where id = p_id;
  select coalesce(nullif(btrim(full_name), ''), 'Përdoruesi') into v_name from public.profiles where id = p_actor;
  perform atomx_okr_private.log_event('work_item', p_item, 'attachment_removed', p_actor, v_name, null,
    jsonb_build_object('file', v_row.file_name));
  return to_jsonb(v_row);
end $$;

-- 2) Recurring tasks: completing one creates the next. No scheduler needed.
alter table public.work_items
  add column repeat_every text check (repeat_every in ('day','week','month'));

create function public.work_set_repeat(p_actor uuid, p_item uuid, p_expected_revision integer, p_repeat text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_item public.work_items; v_row public.work_items;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_item from public.work_items where id = p_item for update;
  if not found then raise exception 'Detyra nuk u gjet.' using errcode = 'P0002'; end if;
  if v_item.revision <> p_expected_revision then
    raise exception 'Detyra është ndryshuar nga dikush tjetër. Rifresko faqen.' using errcode = 'PT409';
  end if;
  if p_repeat is not null then
    if p_repeat not in ('day','week','month') then raise exception 'Zgjidh përsëritjen.' using errcode = '22023'; end if;
    if v_item.item_type <> 'task' then raise exception 'Përsëriten vetëm detyrat.' using errcode = '22023'; end if;
    if v_item.status in ('done','cancelled') then raise exception 'Detyra është e mbyllur.' using errcode = '22023'; end if;
    if v_item.due_date is null then raise exception 'Vendos afatin para se ta bësh të përsëritshme.' using errcode = '22023'; end if;
  end if;
  update public.work_items set repeat_every = p_repeat, revision = revision + 1, updated_at = now()
  where id = p_item returning * into v_row;
  perform atomx_okr_private.log_event('work_item', p_item, 'repeat_changed', p_actor, v_name, null,
    jsonb_build_object('repeat', p_repeat));
  return to_jsonb(v_row);
end $$;

create function atomx_projects_private.spawn_next_task() returns trigger
language plpgsql set search_path = pg_catalog, public as $$
declare v_step interval; v_due date; v_n integer := 1; v_assignee uuid; v_reviewer uuid; v_next public.work_items;
begin
  v_step := case new.repeat_every when 'day' then interval '1 day' when 'week' then interval '1 week' else interval '1 month' end;
  -- Next date after both the old deadline and today, counted from the old deadline.
  loop
    v_due := (coalesce(new.due_date, current_date) + v_step * v_n)::date;
    exit when v_due > current_date;
    v_n := v_n + 1;
  end loop;
  v_assignee := case when atomx_projects_private.is_member(new.project_id, new.assignee_id) then new.assignee_id end;
  v_reviewer := case when atomx_projects_private.is_member(new.project_id, new.reviewer_id) then new.reviewer_id end;
  insert into public.work_items (project_id, parent_id, milestone_id, item_type, category, priority, title,
    description, assignee_id, reviewer_id, estimated_hours, due_date, repeat_every, created_by)
  values (new.project_id, new.parent_id, new.milestone_id, new.item_type, new.category, new.priority, new.title,
    new.description, v_assignee, v_reviewer, new.estimated_hours, v_due, new.repeat_every, new.created_by)
  returning * into v_next;
  insert into public.work_item_criteria (work_item_id, title, mandatory)
  select v_next.id, title, mandatory from public.work_item_criteria where work_item_id = new.id order by created_at;
  if v_assignee is not null then
    insert into public.notifications (user_id, title, message)
    values (v_assignee, 'Detyrë e përsëritur', format('#%s %s, afati %s', v_next.number, v_next.title, to_char(v_due, 'DD.MM.YYYY')));
  end if;
  -- The repetition moves to the new task, so reopening the old one cannot duplicate it.
  new.repeat_every := null;
  return new;
end $$;
revoke all on function atomx_projects_private.spawn_next_task() from public, anon, authenticated;
grant execute on function atomx_projects_private.spawn_next_task() to service_role;

create trigger work_items_repeat before update of status on public.work_items
  for each row when (new.status = 'done' and old.status is distinct from 'done' and new.repeat_every is not null)
  execute function atomx_projects_private.spawn_next_task();

-- 3) Bulk assignment by the Director. All or nothing.
create function public.work_bulk_assign(p_actor uuid, p_project uuid, p_items uuid[], p_assignee uuid)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_item public.work_items; v_count integer := 0; v_ids uuid[];
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select coalesce(array_agg(distinct i), '{}') into v_ids from unnest(p_items) i;
  if cardinality(v_ids) < 1 or cardinality(v_ids) > 100 then
    raise exception 'Zgjidh nga 1 deri në 100 detyra.' using errcode = '22023';
  end if;
  perform 1 from public.projects where id = p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode = 'P0002'; end if;
  if p_assignee is not null and not atomx_projects_private.is_member(p_project, p_assignee) then
    raise exception 'Përgjegjësi duhet të jetë anëtar aktiv i projektit.' using errcode = '22023';
  end if;
  if (select count(*) from public.work_items
      where id = any(v_ids) and project_id = p_project and status not in ('done','cancelled')) <> cardinality(v_ids) then
    raise exception 'Disa detyra nuk janë më të hapura. Rifresko faqen.' using errcode = 'PT409';
  end if;
  for v_item in select * from public.work_items where id = any(v_ids) order by number for update loop
    if p_assignee is not null and v_item.reviewer_id = p_assignee then
      raise exception 'Te #% ky person është shqyrtues; shqyrtuesi duhet të jetë tjetër.', v_item.number using errcode = '22023';
    end if;
    if v_item.assignee_id is distinct from p_assignee then
      update public.work_items set assignee_id = p_assignee, revision = revision + 1, updated_at = now()
      where id = v_item.id;
      perform atomx_okr_private.log_event('work_item', v_item.id, 'updated', p_actor, v_name, null,
        jsonb_build_object('project_id', p_project, 'bulk', true));
      v_count := v_count + 1;
    end if;
  end loop;
  if v_count > 0 and p_assignee is not null and p_assignee <> p_actor then
    insert into public.notifications (user_id, title, message)
    values (p_assignee, 'Detyra të reja', format('%s të caktoi detyra: %s.', v_name, v_count));
  end if;
  return jsonb_build_object('updated', v_count);
end $$;

revoke all on function public.work_add_attachment(uuid,uuid,uuid,text,text,text,integer) from public, anon, authenticated;
revoke all on function public.work_remove_attachment(uuid,uuid,uuid) from public, anon, authenticated;
revoke all on function public.work_set_repeat(uuid,uuid,integer,text) from public, anon, authenticated;
revoke all on function public.work_bulk_assign(uuid,uuid,uuid[],uuid) from public, anon, authenticated;
grant execute on function public.work_add_attachment(uuid,uuid,uuid,text,text,text,integer) to service_role;
grant execute on function public.work_remove_attachment(uuid,uuid,uuid) to service_role;
grant execute on function public.work_set_repeat(uuid,uuid,integer,text) to service_role;
grant execute on function public.work_bulk_assign(uuid,uuid,uuid[],uuid) to service_role;

notify pgrst, 'reload schema';
commit;
