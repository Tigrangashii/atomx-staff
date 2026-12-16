begin;
set local lock_timeout = '5s';

-- Strategy is company-confidential: the Director reads all of it. Everyone else,
-- HR included, reads only non-draft objectives they own or for which they own a
-- key result. (Before, HR read the whole strategy.)
create or replace function atomx_okr_private.can_read_objective(p_objective uuid) returns boolean
language sql stable security definer set search_path = pg_catalog, public as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.is_active and (
      p.role = 'owner'
      or exists (
        select 1 from public.objectives o
        where o.id = p_objective and o.status <> 'draft' and (
          o.owner_id = p.id
          or exists (select 1 from public.key_results k
                     where k.objective_id = o.id and k.owner_id = p.id))))
  )
$$;

notify pgrst, 'reload schema';
commit;
