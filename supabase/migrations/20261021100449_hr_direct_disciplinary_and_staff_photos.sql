-- Direct HR issuance, inclusive Monday-Friday suspension dates, and protected staff photos.
-- Apply after disciplinary_leave_deductions. No historical rewrites/deductions/notifications.
begin;
set local lock_timeout='5s';

create function atomx_hr_private.disciplinary_period(d jsonb)
returns jsonb language plpgsql immutable security invoker set search_path=pg_catalog,public as $$
declare first_day date; last_day date; days integer;
begin
  if jsonb_typeof(d) is distinct from 'object' or octet_length(d::text)>100000
    or coalesce(d->>'action_type','') not in ('warning','written_warning','suspension','other')
    or nullif(trim(d->>'reason'),'') is null or length(d->>'reason')>10000
    or length(coalesce(d->>'description',''))>10000 or length(coalesce(d->>'protocol_number',''))>100
    or jsonb_typeof(d->'start_date') is distinct from 'string'
    or jsonb_typeof(d->'end_date') is distinct from 'string'
    or d->>'start_date' !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
    or d->>'end_date' !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
    or d->>'start_date' like '0000-%' or d->>'end_date' like '0000-%' then
    raise exception 'Plotëso llojin, periudhën Nga–Deri dhe arsyen.' using errcode='22023';
  end if;
  first_day:=(d->>'start_date')::date; last_day:=(d->>'end_date')::date;
  if last_day<first_day or last_day-first_day>365 then
    raise exception 'Periudha duhet të jetë e vlefshme, deri në 366 ditë kalendarike.' using errcode='22023';
  end if;
  select count(*)::integer into days from generate_series(0,last_day-first_day) as g(n)
    where extract(isodow from first_day+n) between 1 and 5;
  return jsonb_build_object(
    'action_type',d->>'action_type','start_date',first_day::text,'end_date',last_day::text,
    'reason',trim(d->>'reason'),'description',trim(coalesce(d->>'description','')),
    'protocol_number',trim(coalesce(d->>'protocol_number','')),
    'leave_deduction_days',case when d->>'action_type'='suspension' then days else 0 end,
    'issuance_mode','hr_direct','day_basis','weekdays_inclusive');
end $$;
revoke all on function atomx_hr_private.disciplinary_period(jsonb) from public,anon,authenticated;
grant execute on function atomx_hr_private.disciplinary_period(jsonb) to service_role;

create or replace function public.hr_create_case(p_actor uuid,p_kind text,p_details jsonb)
returns public.hr_cases language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; r text; employee uuid; employee_name text; d jsonb;
begin
  select role::text into r from public.profiles where id=p_actor and is_active for share;
  if r is null then raise exception 'Nuk ke qasje.' using errcode='42501'; end if;
  if p_kind='disciplinary' then
    if r<>'manager' then raise exception 'Vetëm HR cakton masën disiplinore.' using errcode='42501'; end if;
    employee:=(p_details->>'employee_id')::uuid;
    if employee is null or employee=p_actor then raise exception 'Nuk mund t’i caktosh masë vetes.' using errcode='42501'; end if;
    select full_name into employee_name from public.profiles where id=employee and is_active for share;
    if not found then raise exception 'Punëtori nuk u gjet.' using errcode='P0002'; end if;
    d:=atomx_hr_private.disciplinary_period(p_details);
    insert into public.hr_cases(kind,source_id,employee_id,employee_name,created_by,state,stage,details)
    values('disciplinary',gen_random_uuid(),employee,employee_name,p_actor,'approved','hr',d) returning * into c;
    -- record_event owns the immutable audit/deduction transaction; no approval event.
    perform atomx_hr_private.record_event(c,p_actor,'disciplinary_issued',null,false);
    insert into public.notifications(user_id,title,message)
    values(employee,'Masë disiplinore','Ju është caktuar një masë disiplinore nga HR. Ju lutem shikoni Masat disiplinore për detaje.');
    return c;
  end if;
  if p_kind is distinct from 'equipment' then raise exception 'Lloj i pavlefshëm.' using errcode='22023'; end if;
  perform atomx_hr_private.validate_details(p_kind,p_details);
  select full_name into employee_name from public.profiles where id=p_actor and is_active;
  if not exists(select 1 from public.profiles where is_active and id<>p_actor and role='manager') then
    raise exception 'Nuk ka shqyrtues tjetër aktiv për këtë kërkesë.';
  end if;
  insert into public.hr_cases(kind,source_id,employee_id,employee_name,created_by,stage,details)
  values('equipment',gen_random_uuid(),p_actor,employee_name,p_actor,'hr',p_details) returning * into c;
  perform atomx_hr_private.record_event(c,p_actor,'submitted');
  return c;
end $$;
revoke all on function public.hr_create_case(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.hr_create_case(uuid,text,jsonb) to service_role;

-- A distinct RPC makes the new client fail closed until this migration is applied.
create function public.hr_issue_disciplinary(p_actor uuid,p_details jsonb)
returns public.hr_cases language sql security invoker set search_path=pg_catalog,public as $$
  select public.hr_create_case(p_actor,'disciplinary',p_details)
$$;
revoke all on function public.hr_issue_disciplinary(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.hr_issue_disciplinary(uuid,jsonb) to service_role;

create or replace function public.hr_review_case(p_actor uuid,p_id uuid,p_revision int,p_action text,p_comment text default '',p_protocol text default null)
returns public.hr_cases language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; r text; n text; v_next text;
begin
  select role::text,full_name into r,n from public.profiles where id=p_actor and is_active;
  select * into c from public.hr_cases where id=p_id for update;
  if not found then raise exception 'Kërkesa nuk u gjet.' using errcode='P0002'; end if;
  if c.kind='disciplinary' then raise exception 'Masat caktohen direkt nga HR, pa aprovim.' using errcode='42501'; end if;
  if c.employee_id is null then raise exception 'Llogaria është fshirë; ky regjistrim është historik.' using errcode='PT409'; end if;
  if c.revision is distinct from p_revision then raise exception 'Kërkesa ndryshoi. Rifresko dhe provo përsëri.' using errcode='PT409'; end if;
  if r is null or r not in ('owner','manager') or (c.employee_id=p_actor and not (r='manager' and c.kind='leave' and c.stage='hr' and p_action='escalate')) then raise exception 'Nuk lejohet ky vendim, përfshirë aprovimin e kërkesës personale.' using errcode='42501'; end if;
  if c.kind='leave' and c.stage='hr' and r<>'manager' then raise exception 'Pushimi duhet të shqyrtohet fillimisht nga HR.' using errcode='42501'; end if;
  if c.stage='director' and r<>'owner' then raise exception 'Vetëm Drejtori mund të vendosë në këtë hap.' using errcode='42501'; end if;
  if c.kind='equipment' and r<>'manager' then raise exception 'Vetëm HR shqyrton pajisjet.' using errcode='42501'; end if;
  if c.kind='disciplinary' and r<>'owner' then raise exception 'Vendimin e masës e merr Drejtori.' using errcode='42501'; end if;
  if c.state in ('approved','rejected','returned','cancelled') then raise exception 'Kërkesa është përfunduar ose pret ridërgimin.' using errcode='PT409'; end if;
  p_comment:=trim(coalesce(p_comment,''));
  if length(p_comment)>2000 or (p_action in ('return','reject','escalate') and length(p_comment)=0) then raise exception 'Shkruaj arsyen (deri në 2000 karaktere).'; end if;
  if p_action='start_review' and c.state in ('legacy','submitted') then v_next:='under_review';
  elsif c.state='legacy' then raise exception 'Fillimisht hape shqyrtimin e raportit historik.';
  elsif p_action='approve' then v_next:='approved';
  elsif p_action='reject' then v_next:='rejected';
  elsif p_action='return' and c.kind<>'equipment' then v_next:='returned';
  elsif p_action='escalate' and c.kind in ('report','leave') and c.stage='hr' and r='manager' then
    if not exists(select 1 from public.profiles where role='owner' and is_active and id<>c.employee_id) then raise exception 'Nuk ka Drejtor tjetër që mund ta shqyrtojë kërkesën personale.'; end if;
    v_next:='submitted'; c.stage:='director';
  else raise exception 'Veprim i pavlefshëm.'; end if;
  if c.kind='disciplinary' and p_action='approve' then
    if nullif(trim(coalesce(p_protocol,c.details->>'protocol_number')),'') is null then raise exception 'Numri i protokollit është i detyrueshëm.'; end if;
    c.details:=c.details || jsonb_build_object('protocol_number',trim(coalesce(p_protocol,c.details->>'protocol_number')));
  end if;
  update public.hr_cases set state=v_next,stage=c.stage,details=c.details,hr_decision=case when r='manager' then p_action else hr_decision end,director_decision=case when r='owner' then p_action else director_decision end,revision=revision+1,updated_at=now() where id=c.id returning * into c;
  if c.kind='leave' and v_next in ('approved','rejected') then
    update public.leave_requests set status=v_next::public.leave_status,approved_by=p_actor,approved_at=now(),rejection_reason=case when v_next='rejected' then p_comment else null end where id=c.source_id;
  elsif c.kind='report' and v_next in ('approved','rejected') then
    update public.daily_reports set status='reviewed',reviewed_by=p_actor,reviewed_at=now() where id=c.source_id;
  end if;
  perform atomx_hr_private.record_event(c,p_actor,p_action,p_comment);
  return c;
end $$;

create or replace function public.hr_resubmit_case(p_actor uuid,p_id uuid,p_revision int,p_details jsonb)
returns public.hr_cases language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; r text; d jsonb;
begin
  select role::text into r from public.profiles where id=p_actor and is_active;
  select * into c from public.hr_cases where id=p_id for update;
  if not found then raise exception 'Kërkesa nuk u gjet.' using errcode='P0002'; end if;
  if c.kind='disciplinary' then raise exception 'Masat disiplinore nuk kanë ridërgim ose aprovim.' using errcode='42501'; end if;
  if c.revision is distinct from p_revision or c.state<>'returned' then raise exception 'Kërkesa ka ndryshuar ose nuk është kthyer për përmirësim.' using errcode='PT409'; end if;
  if r is null or (c.kind='disciplinary' and r<>'manager') or (c.kind<>'disciplinary' and c.employee_id<>p_actor) then raise exception 'Nuk ke të drejtë ta ridërgosh.' using errcode='42501'; end if;
  if c.kind='equipment' then raise exception 'Pajisjet nuk kanë ridërgim.'; end if;
  d:=c.details || p_details;
  -- Identities and original report date cannot be reassigned during correction.
  d:=d || jsonb_build_object('employee_id',c.employee_id);
  if c.kind='report' then d:=d || jsonb_build_object('report_date',c.details->>'report_date'); end if;
  perform atomx_hr_private.validate_details(c.kind,d);
  if c.kind='report' then
    update public.daily_reports set project_name=d->>'project_name',content=d->>'content',completed_tasks=d->>'completed_tasks',problems=nullif(d->>'problems',''),hours_worked=(d->>'hours_worked')::numeric,project_status=(d->>'project_status')::public.project_status,tomorrow_plan=d->>'tomorrow_plan',status='submitted',reviewed_by=null,reviewed_at=null where id=c.source_id;
  elsif c.kind='leave' then
    if d->>'leave_type'='sick' and nullif(c.details->>'medical_certificate_path','') is null then raise exception 'Për ndryshimin në pushim mjekësor duhet kërkesë e re me dëshmi.'; end if;
    update public.leave_requests set leave_type=(d->>'leave_type')::public.leave_type,start_date=(d->>'start_date')::date,end_date=(d->>'end_date')::date,reason=d->>'reason',status='pending',approved_by=null,approved_at=null,rejection_reason=null where id=c.source_id;
  end if;
  update public.hr_cases set details=d,state='submitted',stage=case when kind='disciplinary' then 'director' else 'hr' end,hr_decision=null,director_decision=null,revision=revision+1,updated_at=now() where id=c.id returning * into c;
  perform atomx_hr_private.record_event(c,p_actor,'resubmitted'); return c;
end $$;

create or replace function public.hr_register_file(p_actor uuid,p_id uuid,p_revision int,p_file uuid,p_name text,p_path text,p_mime text,p_size int)
returns void language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; n text;
begin
  select full_name into n from public.profiles where id=p_actor and role='manager' and is_active;
  if n is null then raise exception 'Vetëm HR ngarkon dokumente.' using errcode='42501'; end if;
  select * into c from public.hr_cases where id=p_id for update;
  if not found then raise exception 'Kërkesa nuk u gjet.' using errcode='P0002'; end if;
  if c.revision is distinct from p_revision or c.kind<>'disciplinary' or c.state not in ('submitted','returned','approved') then raise exception 'Gjendja ndryshoi. Rifresko kërkesën.' using errcode='PT409'; end if;
  if p_path<>p_id::text||'/'||p_file::text or p_mime not in ('application/pdf','image/jpeg','image/png') or p_size not between 1 and 10485760 then raise exception 'Dokument i pavlefshëm.'; end if;
  insert into public.disciplinary_documents(id,case_id,file_name,storage_path,mime_type,file_size,uploaded_by)values(p_file,p_id,p_name,p_path,p_mime,p_size,p_actor);
  update public.hr_cases set revision=revision+1,updated_at=now() where id=p_id returning * into c;
  insert into public.hr_case_events(case_id,actor_id,actor_name,actor_role,action,comment,snapshot)values(c.id,p_actor,n,'manager','file_added',p_name,to_jsonb(c)||jsonb_build_object('attachment',jsonb_build_object('id',p_file,'file_name',p_name,'mime_type',p_mime,'file_size',p_size)));
end$$;

revoke all on function public.hr_review_case(uuid,uuid,int,text,text,text) from public,anon,authenticated;
grant execute on function public.hr_review_case(uuid,uuid,int,text,text,text) to service_role;
revoke all on function public.hr_resubmit_case(uuid,uuid,int,jsonb) from public,anon,authenticated;
grant execute on function public.hr_resubmit_case(uuid,uuid,int,jsonb) to service_role;
revoke all on function public.hr_register_file(uuid,uuid,int,uuid,text,text,text,int) from public,anon,authenticated;
grant execute on function public.hr_register_file(uuid,uuid,int,uuid,text,text,text,int) to service_role;

create or replace function atomx_hr_private.record_disciplinary_deduction()
returns trigger language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; days integer; normalized jsonb;
begin
  select * into c from public.hr_cases where id=new.case_id for update;
  if c.kind<>'disciplinary' then return new; end if;
  if new.action='approve' then
    raise exception 'Masat disiplinore nuk kanë aprovim.' using errcode='42501';
  end if;
  if new.action<>'disciplinary_issued' then return new; end if;
  if c.state<>'approved' or c.stage<>'hr' or c.employee_id is null
    or new.actor_role<>'manager' or new.actor_id is null or new.actor_id=c.employee_id
    or c.created_by is distinct from new.actor_id
    or not exists(select 1 from public.profiles where id=new.actor_id and role='manager' and is_active)
    or new.snapshot is distinct from to_jsonb(c) then
    raise exception 'Masa kërkon caktim të vlefshëm nga HR.' using errcode='42501';
  end if;
  normalized:=atomx_hr_private.disciplinary_period(c.details);
  if normalized is distinct from c.details then raise exception 'Periudhë ose zbritje e pavlefshme.'; end if;
  days:=(normalized->>'leave_deduction_days')::integer;
  if days>0 then
    insert into public.disciplinary_leave_deductions(case_id,event_id,employee_id,employee_name,days,approved_by,created_at)
    values(c.id,new.id,c.employee_id,c.employee_name,days,new.actor_id,new.created_at);
  end if;
  return new;
end $$;
comment on table public.disciplinary_leave_deductions is
  'Immutable deductions: historical director approvals retained; new HR-issued suspensions deduct inclusive weekdays atomically. No retroactive recalculation.';

-- Reuse the existing avatar_url column as a private Storage object path, not a public URL.
create function atomx_hr_private.guard_staff_photo()
returns trigger language plpgsql security invoker set search_path=pg_catalog,public as $$
begin
  if ((tg_op='INSERT' and new.avatar_url is not null)
    or (tg_op='UPDATE' and new.avatar_url is distinct from old.avatar_url))
    and current_user not in ('service_role','postgres') then
    raise exception 'Fotografinë e menaxhon vetëm HR ose Drejtori përmes shërbimit.' using errcode='42501';
  end if;
  return new;
end $$;
revoke all on function atomx_hr_private.guard_staff_photo() from public,anon,authenticated;
create trigger profiles_guard_staff_photo before insert or update of avatar_url on public.profiles
for each row execute function atomx_hr_private.guard_staff_photo();
create function public.hr_set_staff_photo(p_actor uuid,p_employee uuid,p_path text,p_previous text)
returns text language plpgsql security invoker set search_path=pg_catalog,public as $$
declare actor_role text; target_role text; previous text;
begin
  select role::text into actor_role from public.profiles where id=p_actor and is_active for share;
  if actor_role is null or actor_role not in ('manager','owner') then
    raise exception 'Fotografinë e menaxhon HR ose Drejtori.' using errcode='42501';
  end if;
  select role::text,avatar_url into target_role,previous from public.profiles where id=p_employee for update;
  if not found then raise exception 'Profili nuk u gjet.' using errcode='P0002'; end if;
  if actor_role='manager' and target_role='owner' then
    raise exception 'Vetëm Drejtori menaxhon fotografinë e Drejtorit.' using errcode='42501';
  end if;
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
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('staff-photos','staff-photos',false,2097152,array['image/png','image/jpeg','image/webp'])
on conflict(id) do nothing;
do $$begin
  if exists(select 1 from storage.buckets where id='staff-photos' and public) then
    raise exception 'Bucket staff-photos duhet të jetë privat.';
  end if;
end $$;
create policy staff_photos_server_only on storage.objects as restrictive for all to anon,authenticated
using(bucket_id<>'staff-photos') with check(bucket_id<>'staff-photos');

notify pgrst,'reload schema';
commit;
