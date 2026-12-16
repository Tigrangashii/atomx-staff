begin;
set local lock_timeout = '5s';

-- Phase H: commits and pull requests from GitHub linked to tasks. Additive only.
create table public.work_item_links (
  work_item_id uuid not null references public.work_items(id) on delete cascade,
  url text not null check (url like 'https://github.com/%' and char_length(url) <= 500),
  kind text not null check (kind in ('commit','pull_request')),
  title text not null check (char_length(title) <= 300),
  state text check (state in ('open','merged','closed')),
  author text check (char_length(author) <= 100),
  updated_at timestamptz not null default now(),
  primary key (work_item_id, url)
);

-- One row per webhook delivery, so a retried delivery changes nothing.
create table public.integration_deliveries (
  delivery_id text primary key check (char_length(delivery_id) between 8 and 100),
  source text not null check (source in ('github')),
  event text not null,
  linked integer not null default 0,
  received_at timestamptz not null default now()
);

alter table public.work_item_links enable row level security;
alter table public.integration_deliveries enable row level security;
revoke all on public.work_item_links, public.integration_deliveries from anon, authenticated;
grant select on public.work_item_links, public.integration_deliveries to authenticated;
grant all on public.work_item_links, public.integration_deliveries to service_role;
create policy work_item_links_read on public.work_item_links for select to authenticated
  using (exists (select 1 from public.work_items w where w.id = work_item_id
                 and atomx_projects_private.can_read_project(w.project_id)));
create policy integration_deliveries_read on public.integration_deliveries for select to authenticated
  using (atomx_okr_private.is_active_owner());

-- p_links: [{number, url, kind, title, state, author}]. Never changes a task's status.
create function public.integration_record_github(p_delivery text, p_event text, p_links jsonb)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_count integer := 0;
begin
  insert into public.integration_deliveries (delivery_id, source, event)
  values (p_delivery, 'github', left(p_event, 60))
  on conflict (delivery_id) do nothing;
  if not found then
    return jsonb_build_object('duplicate', true, 'linked', 0);
  end if;
  insert into public.work_item_links (work_item_id, url, kind, title, state, author)
  select distinct on (w.id, l->>'url')
    w.id, l->>'url', l->>'kind', left(l->>'title', 300), l->>'state', left(l->>'author', 100)
  from jsonb_array_elements(coalesce(p_links, '[]'::jsonb)) l
  join public.work_items w on w.number = (l->>'number')::bigint
  where l->>'url' like 'https://github.com/%' and char_length(l->>'url') <= 500
  on conflict (work_item_id, url) do update
    set title = excluded.title, state = excluded.state, updated_at = now();
  get diagnostics v_count = row_count;
  update public.integration_deliveries set linked = v_count where delivery_id = p_delivery;
  return jsonb_build_object('duplicate', false, 'linked', v_count);
end $$;

revoke all on function public.integration_record_github(text,text,jsonb) from public, anon, authenticated;
grant execute on function public.integration_record_github(text,text,jsonb) to service_role;

notify pgrst, 'reload schema';
commit;
