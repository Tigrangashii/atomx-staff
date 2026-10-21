-- Corrective migration after project_monthly_progress; do not rerun the column migration.
-- HR can enter all active project Workspaces and report progress without assignment.
-- Employees still need assignment. No new table, no progress rewrite, no material write grants.
begin;
set local lock_timeout = '5s';

create policy projects_hr_read on public.projects
for select to authenticated using (
  is_active and exists(select 1 from public.profiles p
    where p.id=(select auth.uid()) and p.role='manager' and p.is_active)
);
create policy project_folders_hr_read on public.project_folders
for select to authenticated using (
  exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='manager' and p.is_active)
  and exists(select 1 from public.projects p where p.id=project_folders.project_id and p.is_active)
);
create policy project_files_hr_read on public.project_files
for select to authenticated using (
  exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='manager' and p.is_active)
  and exists(select 1 from public.projects p where p.id=project_files.project_id and p.is_active)
);
create policy project_storage_hr_read on storage.objects
for select to authenticated using (
  bucket_id='project-files'
  and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='manager' and p.is_active)
  and exists(select 1 from public.projects p where p.id::text=split_part(storage.objects.name,'/',1) and p.is_active)
);
-- Keep assigned employees' existing read scope, without casting arbitrary
-- Storage names to UUID (a malformed object name must not break HR downloads).
drop policy if exists "Assigned users can read project files storage" on storage.objects;
create policy "Assigned users can read project files storage" on storage.objects
for select to authenticated using (
  bucket_id='project-files' and exists (
    select 1 from public.project_assignments pa
    where pa.project_id::text=split_part(storage.objects.name,'/',1)
      and pa.user_id=(select auth.uid())
  )
);
grant select on public.projects,public.project_folders,public.project_files to authenticated;

create or replace function public.project_record_monthly_progress(
  p_actor uuid,p_project uuid,p_month text,p_percentage numeric,p_expected_revision integer
) returns jsonb language plpgsql security invoker set search_path=pg_catalog,public set lock_timeout='5s' as $$
declare actor_name text; progress jsonb; previous jsonb; entry jsonb; active boolean; revision integer;
begin
  select coalesce(nullif(trim(full_name),''),'HR') into actor_name from public.profiles
  where id=p_actor and role='manager' and is_active for share;
  if not found then raise exception 'Vetëm HR mund të regjistrojë progresin.' using errcode='42501'; end if;
  if p_month is null or p_month !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_month like '0000-%' then
    raise exception 'Zgjidh muajin dhe vitin e vlefshëm.' using errcode='22023';
  end if;
  if p_month>to_char(now() at time zone 'Europe/Budapest','YYYY-MM') then
    raise exception 'Nuk mund të raportosh për një muaj të ardhshëm.' using errcode='22023';
  end if;
  if p_percentage is null or p_percentage not between 0 and 100 or round(p_percentage,2)<>p_percentage then
    raise exception 'Progresi duhet të jetë nga 0 deri në 100, me deri dy shifra pas presjes.' using errcode='22023';
  end if;
  if p_expected_revision is null or p_expected_revision<0 then
    raise exception 'Version i pavlefshëm i raportimit.' using errcode='22023';
  end if;
  select monthly_progress,is_active into progress,active from public.projects where id=p_project for update;
  if not found then raise exception 'Projekti nuk u gjet.' using errcode='P0002'; end if;
  if not active then raise exception 'Projekti nuk është aktiv.' using errcode='42501'; end if;
  previous:=progress->p_month;
  revision:=coalesce((previous->>'revision')::integer,0);
  if revision<>p_expected_revision then
    raise exception 'Ky muaj është ndryshuar. Rifresko dhe kontrollo vlerën para ruajtjes.' using errcode='PT409';
  end if;
  if previous is not null and (previous->>'percentage')::numeric=p_percentage then return previous; end if;
  entry:=jsonb_build_object('percentage',p_percentage,'reported_by',p_actor,
    'reported_name',actor_name,'reported_at',now(),'revision',revision+1,
    'history',case when previous is null then '[]'::jsonb
      else coalesce(previous->'history','[]'::jsonb)||jsonb_build_array(previous-'history') end);
  -- Merge under the project lock: a different month's report must never be lost.
  update public.projects set monthly_progress=progress||jsonb_build_object(p_month,entry) where id=p_project;
  return entry;
end $$;
revoke all on function public.project_record_monthly_progress(uuid,uuid,text,numeric,integer) from public,anon,authenticated;
grant execute on function public.project_record_monthly_progress(uuid,uuid,text,numeric,integer) to service_role;

notify pgrst,'reload schema';
commit;
