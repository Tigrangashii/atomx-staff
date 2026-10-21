-- After hr_direct_disciplinary_and_staff_photos. Allow active HR to manage Director photos.
-- Only replaces the authorized setter; no data, bucket or employee permission changes.
begin;
set local lock_timeout='5s';

create or replace function public.hr_set_staff_photo(p_actor uuid,p_employee uuid,p_path text,p_previous text)
returns text language plpgsql security invoker set search_path=pg_catalog,public as $$
declare actor_role text; previous text;
begin
  select role::text into actor_role from public.profiles where id=p_actor and is_active for share;
  if actor_role is null or actor_role not in ('manager','owner') then
    raise exception 'Fotografinë e menaxhon HR ose Drejtori.' using errcode='42501';
  end if;
  select avatar_url into previous from public.profiles where id=p_employee for update;
  if not found then raise exception 'Profili nuk u gjet.' using errcode='P0002'; end if;
  if previous is distinct from p_previous then raise exception 'Fotografia ndryshoi. Rifresko dhe provo përsëri.' using errcode='PT409'; end if;
  if p_path is null or split_part(p_path,'/',1)<>p_employee::text
    or p_path !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$' then
    raise exception 'Fotografi e pavlefshme.' using errcode='22023';
  end if;
  update public.profiles set avatar_url=p_path where id=p_employee;
  return p_path;
end $$;
revoke all on function public.hr_set_staff_photo(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.hr_set_staff_photo(uuid,uuid,text,text) to service_role;

notify pgrst,'reload schema';
commit;
