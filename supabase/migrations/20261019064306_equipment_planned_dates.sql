-- After equipment_multi_select. Date-only borrowing period; no table/data rewrite.
-- Legacy requests with request_date remain valid and unchanged.
begin;
set local lock_timeout = '5s';

create or replace function atomx_hr_private.validate_details(p_kind text,d jsonb)
returns void language plpgsql security invoker set search_path=pg_catalog,public as $$
begin
  if jsonb_typeof(d)<>'object' or octet_length(d::text)>100000 then raise exception 'Të dhëna të pavlefshme.'; end if;
  if p_kind='report' then
    if nullif(trim(d->>'project_name'),'') is null or nullif(trim(d->>'content'),'') is null or nullif(trim(d->>'completed_tasks'),'') is null or nullif(trim(d->>'tomorrow_plan'),'') is null or coalesce(d->>'project_status','') not in ('completed','in_progress','waiting','blocked') or coalesce((d->>'hours_worked')::numeric,-1) not between 0 and 24 then raise exception 'Plotëso fushat e detyrueshme dhe orët 0–24.'; end if;
  elsif p_kind='leave' then
    if coalesce(d->>'leave_type','') not in ('annual','sick','unpaid','other') or (d->>'start_date')::date is null or (d->>'end_date')::date is null or (d->>'end_date')::date <= (d->>'start_date')::date then raise exception 'Periudhë e pavlefshme; fundi është dita e kthimit.'; end if;
  elsif p_kind='equipment' then
    if d ? 'equipment_types' then
      if jsonb_typeof(d->'equipment_types') is distinct from 'array' then
        raise exception 'Zgjidh së paku një pajisje të vlefshme.';
      end if;
      if jsonb_array_length(d->'equipment_types') not between 1 and 4 then
        raise exception 'Zgjidh nga një deri në katër pajisje.';
      end if;
      if exists (
        select 1 from jsonb_array_elements(d->'equipment_types') as selected(value)
        where jsonb_typeof(value)<>'string'
          or (value #>> '{}') not in ('laptop','headphones','mouse','keyboard')
      ) or (select count(distinct value) from jsonb_array_elements(d->'equipment_types') as selected(value))
        <> jsonb_array_length(d->'equipment_types') then
        raise exception 'Pajisje të pavlefshme ose të përsëritura.';
      end if;
    elsif coalesce(d->>'equipment_type','') not in ('laptop','other')
      or (d->>'equipment_type'='other' and nullif(trim(d->>'description'),'') is null) then
      raise exception 'Plotëso pajisjen dhe përshkrimin.';
    end if;
    if d ? 'pickup_date' or d ? 'return_date' then
      if jsonb_typeof(d->'pickup_date') is distinct from 'string'
        or jsonb_typeof(d->'return_date') is distinct from 'string'
        or coalesce(d->>'pickup_date','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
        or coalesce(d->>'return_date','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
        or d->>'pickup_date' like '0000-%' or d->>'return_date' like '0000-%' then
        raise exception 'Plotëso datën e marrjes dhe kthimit.';
      end if;
      if (d->>'return_date')::date < (d->>'pickup_date')::date then
        raise exception 'Kthimi nuk mund të jetë para marrjes.';
      end if;
    elsif (d->>'request_date')::date is null then
      raise exception 'Plotëso datën e marrjes dhe kthimit.';
    end if;
    if nullif(trim(d->>'reason'),'') is null then
      raise exception 'Plotëso arsyen e kërkesës.';
    end if;
  elsif p_kind='disciplinary' then
    if coalesce(d->>'action_type','') not in ('warning','written_warning','suspension','other') or (d->>'incident_date')::date is null or nullif(trim(d->>'reason'),'') is null then raise exception 'Plotëso llojin, datën e ngjarjes dhe arsyen.'; end if;
    if d->>'action_type'='suspension' and ((d->>'start_date')::date is null or (d->>'end_date')::date is null or (d->>'end_date')::date < (d->>'start_date')::date) then raise exception 'Periudha e suspendimit nuk është valide.'; end if;
  else raise exception 'Lloj i pavlefshëm.'; end if;
end $$;
revoke all on function atomx_hr_private.validate_details(text,jsonb) from public,anon,authenticated;
grant execute on function atomx_hr_private.validate_details(text,jsonb) to service_role;

notify pgrst,'reload schema';
commit;
