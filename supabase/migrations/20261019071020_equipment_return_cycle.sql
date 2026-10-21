-- After equipment_planned_dates. Return reporting is separate from original approval.
-- Existing cases stay unchanged (NULL return); no historical notifications/backfill.
begin;
set local lock_timeout = '5s';

alter table public.hr_cases add column equipment_return jsonb;
alter table public.hr_cases add constraint hr_cases_equipment_return_check check (
  equipment_return is null or (
    kind='equipment' and jsonb_typeof(equipment_return)='object'
    and equipment_return->>'state' is not null
    and equipment_return->>'state' in ('submitted','correction_requested','confirmed')
    and jsonb_typeof(equipment_return->'report') is not distinct from 'object'
  )
);
comment on column public.hr_cases.equipment_return is
  'Server-owned return cycle. NULL means not reported, never confirmed. Original approval/details remain unchanged.';

-- Use the existing immutable snapshots but route return notifications independently.
create function atomx_hr_private.record_equipment_return_event(p_case public.hr_cases,p_actor uuid,p_action text,p_comment text default null)
returns void language plpgsql security invoker set search_path=pg_catalog,public as $$
declare v_message text;
begin
  perform atomx_hr_private.record_event(p_case,p_actor,p_action,p_comment,false);
  v_message:=p_case.employee_name||': '||case p_action
    when 'equipment_return_submitted' then 'Raporti i kthimit pret verifikimin e HR.'
    when 'equipment_return_correction' then 'Raporti i kthimit kërkon plotësim.'
    else 'HR konfirmoi pranimin e pajisjeve.' end
    ||case when nullif(p_comment,'') is not null then ' '||p_comment else '' end;
  insert into public.notifications(user_id,title,message)
  select id,'Kthimi i pajisjeve',v_message from public.profiles
  where is_active and id<>p_actor and (
    (p_action='equipment_return_submitted' and role='manager')
    or (p_action in ('equipment_return_correction','equipment_return_confirmed') and id=p_case.employee_id)
  );
end $$;
revoke all on function atomx_hr_private.record_equipment_return_event(public.hr_cases,uuid,text,text) from public,anon,authenticated;
grant execute on function atomx_hr_private.record_equipment_return_event(public.hr_cases,uuid,text,text) to service_role;

create function public.hr_submit_equipment_return(p_actor uuid,p_id uuid,p_revision int,p_report jsonb)
returns public.hr_cases language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; expected jsonb; row jsonb; report jsonb; actual_date date;
begin
  if not exists(select 1 from public.profiles where id=p_actor and is_active) then
    raise exception 'Nuk ke qasje.' using errcode='42501';
  end if;
  select * into c from public.hr_cases where id=p_id for update;
  if not found then raise exception 'Kërkesa nuk u gjet.' using errcode='P0002'; end if;
  if c.employee_id is distinct from p_actor then raise exception 'Vetëm punëtori i kësaj kërkese raporton kthimin.' using errcode='42501'; end if;
  if c.revision is distinct from p_revision or c.kind<>'equipment' or c.state<>'approved'
    or (c.equipment_return is not null and c.equipment_return->>'state'<>'correction_requested') then
    raise exception 'Gjendja ndryshoi ose kthimi nuk mund të raportohet. Rifresko kërkesën.' using errcode='PT409';
  end if;
  if jsonb_typeof(p_report) is distinct from 'object' or octet_length(p_report::text)>100000 then
    raise exception 'Raport i pavlefshëm.';
  end if;
  if jsonb_typeof(p_report->'actual_return_date') is distinct from 'string'
    or p_report->>'actual_return_date' !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
    or p_report->>'actual_return_date' like '0000-%' then raise exception 'Plotëso datën reale të kthimit.'; end if;
  actual_date:=(p_report->>'actual_return_date')::date;
  if actual_date>(now() at time zone 'Europe/Budapest')::date
    or actual_date<(c.created_at at time zone 'Europe/Budapest')::date then
    raise exception 'Data reale e kthimit duhet të jetë nga data e kërkesës deri sot.';
  end if;
  expected:=case when c.details ? 'equipment_types' then c.details->'equipment_types'
    else jsonb_build_array(c.details->>'equipment_type') end;
  if jsonb_typeof(expected) is distinct from 'array' then raise exception 'Lista e pajisjeve nuk është valide.'; end if;
  if jsonb_array_length(expected) not between 1 and 4 or exists(
    select 1 from jsonb_array_elements(expected) as d(value)
    where jsonb_typeof(value)<>'string' or value #>> '{}' not in ('laptop','headphones','mouse','keyboard','other')
  ) then raise exception 'Lista e pajisjeve nuk është valide.'; end if;
  if jsonb_typeof(p_report->'conditions') is distinct from 'array' then raise exception 'Shëno gjendjen e çdo pajisjeje.'; end if;
  if jsonb_array_length(p_report->'conditions')<>jsonb_array_length(expected)
    or (select count(distinct value->>'equipment_type') from jsonb_array_elements(p_report->'conditions') as d(value))<>jsonb_array_length(expected) then
    raise exception 'Raporto çdo pajisje të kërkesës, pa përsëritje.';
  end if;
  for row in select value from jsonb_array_elements(p_report->'conditions') as d(value) loop
    if jsonb_typeof(row) is distinct from 'object'
      or jsonb_typeof(row->'equipment_type') is distinct from 'string'
      or not (expected @> jsonb_build_array(row->>'equipment_type'))
      or jsonb_typeof(row->'condition') is distinct from 'string'
      or row->>'condition' not in ('good','problem')
      or jsonb_typeof(row->'problem_description') is distinct from 'string'
      or length(row->>'problem_description')>2000
      or (row->>'condition'='problem' and nullif(trim(row->>'problem_description'),'') is null) then
      raise exception 'Shëno gjendjen e çdo pajisjeje dhe përshkruaj problemet, nëse ka (deri në 2000 karaktere).';
    end if;
  end loop;
  if jsonb_typeof(p_report->'work_report') is distinct from 'string'
    or nullif(trim(p_report->>'work_report'),'') is null or length(p_report->>'work_report')>4000 then
    raise exception 'Përshkruaj punën e realizuar (deri në 4000 karaktere).';
  end if;
  if jsonb_typeof(p_report->'goal_outcome') is distinct from 'string'
    or p_report->>'goal_outcome' not in ('yes','partly','no')
    or jsonb_typeof(p_report->'goal_explanation') is distinct from 'string'
    or length(p_report->>'goal_explanation')>2000
    or (p_report->>'goal_outcome'<>'yes' and nullif(trim(p_report->>'goal_explanation'),'') is null) then
    raise exception 'Shëno nëse qëllimi u përmbush dhe shpjego përgjigjen Pjesërisht ose Jo (deri në 2000 karaktere).';
  end if;
  if p_report->'office_delivered' is distinct from 'true'::jsonb then
    raise exception 'Konfirmo se pajisjet e listuara i ke dorëzuar në zyrë.';
  end if;
  -- Persist only report fields, never caller-supplied state/reviewer/identity.
  select jsonb_build_object(
    'actual_return_date',actual_date::text,
    'conditions',jsonb_agg(jsonb_build_object('equipment_type',value->>'equipment_type','condition',value->>'condition',
      'problem_description',case when value->>'condition'='problem' then trim(value->>'problem_description') else '' end) order by ord),
    'work_report',trim(p_report->>'work_report'),'goal_outcome',p_report->>'goal_outcome',
    'goal_explanation',case when p_report->>'goal_outcome'<>'yes' then trim(p_report->>'goal_explanation') else '' end,
    'office_delivered',true) into report
  from jsonb_array_elements(p_report->'conditions') with ordinality as d(value,ord);
  update public.hr_cases set equipment_return=jsonb_build_object('state','submitted','report',report,
    'submitted_at',now(),'reviewed_at',null,'reviewer_name',null,'review_comment',null),
    revision=revision+1,updated_at=now() where id=c.id returning * into c;
  perform atomx_hr_private.record_equipment_return_event(c,p_actor,'equipment_return_submitted');
  return c;
end $$;
revoke all on function public.hr_submit_equipment_return(uuid,uuid,int,jsonb) from public,anon,authenticated;
grant execute on function public.hr_submit_equipment_return(uuid,uuid,int,jsonb) to service_role;

create function public.hr_review_equipment_return(p_actor uuid,p_id uuid,p_revision int,p_action text,p_comment text default '')
returns public.hr_cases language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; n text; next_state text; event_action text;
begin
  select full_name into n from public.profiles where id=p_actor and role='manager' and is_active;
  if not found then raise exception 'Vetëm HR verifikon pranimin e pajisjeve.' using errcode='42501'; end if;
  select * into c from public.hr_cases where id=p_id for update;
  if not found then raise exception 'Kërkesa nuk u gjet.' using errcode='P0002'; end if;
  if c.employee_id is null or c.employee_id=p_actor then raise exception 'Nuk mund të konfirmosh kthimin personal ose të llogarisë së fshirë.' using errcode='42501'; end if;
  if c.revision is distinct from p_revision or c.kind<>'equipment' or c.state<>'approved'
    or c.equipment_return->>'state' is distinct from 'submitted' then
    raise exception 'Gjendja ndryshoi ose nuk ka raport kthimi për verifikim. Rifresko kërkesën.' using errcode='PT409';
  end if;
  p_comment:=trim(coalesce(p_comment,''));
  if length(p_comment)>2000 or (p_action='request_correction' and p_comment='') then raise exception 'Shëno arsyen e plotësimit (deri në 2000 karaktere).'; end if;
  if p_action='confirm' then next_state:='confirmed'; event_action:='equipment_return_confirmed';
  elsif p_action='request_correction' then next_state:='correction_requested'; event_action:='equipment_return_correction';
  else raise exception 'Veprim i pavlefshëm.'; end if;
  update public.hr_cases set equipment_return=equipment_return||jsonb_build_object('state',next_state,
    'reviewed_at',now(),'reviewer_id',p_actor,'reviewer_name',n,'review_comment',p_comment),
    revision=revision+1,updated_at=now() where id=c.id returning * into c;
  perform atomx_hr_private.record_equipment_return_event(c,p_actor,event_action,p_comment);
  return c;
end $$;
revoke all on function public.hr_review_equipment_return(uuid,uuid,int,text,text) from public,anon,authenticated;
grant execute on function public.hr_review_equipment_return(uuid,uuid,int,text,text) to service_role;

notify pgrst,'reload schema';
commit;
