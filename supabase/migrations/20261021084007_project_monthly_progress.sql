-- After the HR migrations and existing projects/project_assignments setup.
-- One JSONB column only: no new table, no inferred or historical progress.
begin;
set local lock_timeout = '5s';

alter table public.projects
  add column monthly_progress jsonb not null default '{}'::jsonb
  check (jsonb_typeof(monthly_progress)='object');
comment on column public.projects.monthly_progress is
  'Server-owned monthly percentages, NOT cumulative. YYYY-MM keys contain percentage, HR identity/time, revision and previous revisions.';

-- Preserve the existing project RLS and owner edits, but never allow a browser
-- (including the Director) to forge HR progress or replace its history.
create function atomx_hr_private.guard_project_monthly_progress()
returns trigger language plpgsql security invoker set search_path=pg_catalog,public as $$
begin
  if (tg_op='INSERT' and new.monthly_progress<>'{}'::jsonb)
    or (tg_op='UPDATE' and new.monthly_progress is distinct from old.monthly_progress) then
    if current_user not in ('service_role','postgres') then
      raise exception 'Progresi mujor ruhet vetëm përmes shërbimit të autorizuar.' using errcode='42501';
    end if;
  end if;
  return new;
end $$;
revoke all on function atomx_hr_private.guard_project_monthly_progress() from public,anon,authenticated;
create trigger projects_guard_monthly_progress before insert or update of monthly_progress on public.projects
for each row execute function atomx_hr_private.guard_project_monthly_progress();

create function public.project_record_monthly_progress(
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
  perform 1 from public.project_assignments where project_id=p_project and user_id=p_actor for share;
  if not found then raise exception 'Duhet të jesh i caktuar në këtë projekt.' using errcode='42501'; end if;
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
grant select on public.projects,public.profiles,public.project_assignments to service_role;
grant update(monthly_progress) on public.projects to service_role;

notify pgrst,'reload schema';
commit;
