begin;
set local lock_timeout = '5s';

-- Customer onboarding steps, support requests and feedback. Director only, like customers. Additive.
create table public.crm_customer_items (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.crm_customers(id) on delete cascade,
  kind text not null check (kind in ('onboarding','support','feedback')),
  title text not null check (char_length(title) between 2 and 200),
  -- feedback only: 1 (bad) to 5 (excellent)
  rating smallint check (rating between 1 and 5),
  done boolean not null default false,
  resolution text check (char_length(resolution) <= 1000),
  done_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  check (rating is null or kind = 'feedback')
);
create index crm_customer_items_customer_idx on public.crm_customer_items(customer_id, created_at);
create index crm_customer_items_creator_idx on public.crm_customer_items(created_by);
alter table public.crm_customer_items enable row level security;
revoke all on public.crm_customer_items from anon, authenticated;
grant select on public.crm_customer_items to authenticated;
grant all on public.crm_customer_items to service_role;
create policy crm_customer_items_read on public.crm_customer_items for select to authenticated
  using (atomx_okr_private.is_active_owner());

-- kind 'onboarding' with no title adds the four standard steps once.
create function public.crm_add_customer_item(p_actor uuid, p_customer uuid, p_kind text, p_title text, p_rating smallint)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_count integer := 1;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  perform 1 from public.crm_customers where id = p_customer for update;
  if not found then raise exception 'Klienti nuk u gjet.' using errcode = 'P0002'; end if;
  if p_kind is null or p_kind not in ('onboarding','support','feedback') then
    raise exception 'Zgjidh llojin.' using errcode = '22023';
  end if;
  if p_kind = 'onboarding' and nullif(btrim(p_title), '') is null then
    if exists (select 1 from public.crm_customer_items where customer_id = p_customer and kind = 'onboarding') then
      raise exception 'Hapat e onboarding-ut janë shtuar tashmë.' using errcode = 'PT409';
    end if;
    insert into public.crm_customer_items (customer_id, kind, title, created_by, created_at)
    select p_customer, 'onboarding', s.title, p_actor, clock_timestamp() + make_interval(secs => s.ord * 0.001)
    from unnest(array['Llogaria e krijuar','Trajnimi i parë','Të dhënat e importuara','Klienti e përdor vetë'])
      with ordinality as s(title, ord);
    v_count := 4;
  else
    if p_kind = 'feedback' and p_rating is not null and p_rating not between 1 and 5 then
      raise exception 'Vlerësimi është 1 deri 5.' using errcode = '22023';
    end if;
    insert into public.crm_customer_items (customer_id, kind, title, rating, done, done_at, created_by)
    values (p_customer, p_kind, atomx_okr_private.clean_text(p_title, 2, 200, 'Përshkrimi'),
      case when p_kind = 'feedback' then p_rating end,
      -- feedback is a record, not something to finish
      p_kind = 'feedback', case when p_kind = 'feedback' then now() end, p_actor);
  end if;
  perform atomx_okr_private.log_event('customer', p_customer, p_kind || '_added', p_actor, v_name, null,
    jsonb_build_object('count', v_count));
  return jsonb_build_object('added', v_count);
end $$;

create function public.crm_set_customer_item(p_actor uuid, p_id uuid, p_done boolean, p_resolution text)
returns jsonb language plpgsql security invoker
set search_path = pg_catalog, public set lock_timeout = '5s' as $$
declare v_name text; v_row public.crm_customer_items; v_text text;
begin
  v_name := atomx_okr_private.owner_name(p_actor);
  select * into v_row from public.crm_customer_items where id = p_id for update;
  if not found then raise exception 'Rekordi nuk u gjet.' using errcode = 'P0002'; end if;
  if v_row.kind = 'feedback' or p_done is null then
    raise exception 'Ky ndryshim nuk lejohet.' using errcode = '22023';
  end if;
  v_text := atomx_okr_private.clean_text(p_resolution, 0, 1000, 'Zgjidhja');
  if p_done and v_row.kind = 'support' and v_text is null then
    raise exception 'Shkruaj si u zgjidh kërkesa.' using errcode = '22023';
  end if;
  update public.crm_customer_items set done = p_done, resolution = case when p_done then v_text end,
    done_at = case when p_done then now() end
  where id = p_id returning * into v_row;
  perform atomx_okr_private.log_event('customer', v_row.customer_id,
    v_row.kind || case when p_done then '_done' else '_reopened' end, p_actor, v_name, v_text,
    jsonb_build_object('item_id', p_id));
  return to_jsonb(v_row);
end $$;

revoke all on function public.crm_add_customer_item(uuid,uuid,text,text,smallint) from public, anon, authenticated;
revoke all on function public.crm_set_customer_item(uuid,uuid,boolean,text) from public, anon, authenticated;
grant execute on function public.crm_add_customer_item(uuid,uuid,text,text,smallint) to service_role;
grant execute on function public.crm_set_customer_item(uuid,uuid,boolean,text) to service_role;

notify pgrst, 'reload schema';
commit;
