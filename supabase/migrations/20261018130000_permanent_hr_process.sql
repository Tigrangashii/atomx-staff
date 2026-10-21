-- Corrective migration AFTER 20261018120000_hr_workflows.sql. Do not rewrite the applied migration.
-- Apply in isolated Dev first with the matching app. This IS the permanent process cutover.
-- No ON/OFF switch remains. Do not run the old hr_workflow_activate.sql afterwards.
begin;
set local lock_timeout = '5s';
lock table public.daily_reports, public.leave_requests in share row exclusive mode;

-- Rename preserves all document rows, references, grants and RLS; Storage paths stay unchanged.
do $$begin
  if exists(select 1 from public.hr_case_files f join public.hr_cases c on c.id=f.case_id where c.kind<>'disciplinary') then
    raise exception 'Reconcile non-disciplinary documents before this migration.';
  end if;
end$$;
alter table public.hr_case_files rename to disciplinary_documents;
alter table public.disciplinary_documents rename constraint hr_case_files_pkey to disciplinary_documents_pkey;
alter table public.disciplinary_documents rename constraint hr_case_files_case_id_fkey to disciplinary_documents_case_id_fkey;
alter table public.disciplinary_documents rename constraint hr_case_files_storage_path_key to disciplinary_documents_storage_path_key;
alter table public.disciplinary_documents rename constraint hr_case_files_file_size_check to disciplinary_documents_file_size_check;
alter table public.disciplinary_documents rename constraint hr_case_files_uploaded_by_fkey to disciplinary_documents_uploaded_by_fkey;
alter policy hr_files_read on public.disciplinary_documents rename to disciplinary_documents_read;
create index disciplinary_documents_case_idx on public.disciplinary_documents(case_id,created_at);
create or replace function atomx_hr_private.guard_disciplinary_document()
returns trigger language plpgsql security invoker set search_path=pg_catalog,public as $$
begin
  if not exists(select 1 from public.hr_cases where id=new.case_id and kind='disciplinary') then
    raise exception 'Dokumenti duhet t’i përkasë një mase disiplinore.' using errcode='23514';
  end if;
  return new;
end$$;
revoke all on function atomx_hr_private.guard_disciplinary_document() from public,anon,authenticated;
create trigger disciplinary_document_case before insert or update of case_id on public.disciplinary_documents
for each row execute function atomx_hr_private.guard_disciplinary_document();

-- email_logs is delivery history only; pending means an in-flight attempt, never a queued job.
create table if not exists public.email_logs (
 id uuid primary key default gen_random_uuid(),email_type text not null,recipient text not null,
 leave_request_id uuid references public.leave_requests(id) on delete set null,
 status text not null check(status in ('pending','sent','failed')),error_message text,
 created_at timestamptz not null default now(),dedupe_key text
);
alter table public.email_logs add column if not exists dedupe_key text;
alter table public.email_logs add column if not exists hr_event_id uuid references public.hr_case_events(id) on delete set null;
alter table public.email_logs add column if not exists subject text;
alter table public.email_logs drop constraint if exists email_logs_status_check;
alter table public.email_logs add constraint email_logs_status_check check(status in ('pending','sent','failed'));
create unique index if not exists email_logs_dedupe_key_uidx on public.email_logs(dedupe_key) where dedupe_key is not null;
create index if not exists email_logs_hr_event_idx on public.email_logs(hr_event_id) where hr_event_id is not null;
alter table public.email_logs enable row level security;
revoke all on public.email_logs from public,anon,authenticated;
grant select on public.email_logs to authenticated;
grant all on public.email_logs to service_role;
drop policy if exists "Owners and managers can view email logs" on public.email_logs;
create policy "Owners and managers can view email logs" on public.email_logs for select to authenticated
using ((select public.current_user_role()) in ('owner','manager'));

-- Preserve old delivery outcomes before retirement. Unsent jobs are logged, not sent retrospectively.
insert into public.email_logs(email_type,recipient,status,error_message,created_at,dedupe_key,hr_event_id,subject)
select 'hr_workflow',o.recipient,case when o.state='sent' then 'sent' else 'failed' end,
 case when o.state='sent' then null else coalesce(o.last_error,'Radha e vjetër u hoq; ky email nuk u dërgua automatikisht.') end,
 e.created_at,'hr:'||o.id::text,o.event_id,o.title
from public.hr_email_outbox o join public.hr_case_events e on e.id=o.event_id
on conflict (dedupe_key) where dedupe_key is not null do update
set status=case when email_logs.status='sent' then 'sent' else excluded.status end,
    error_message=case when email_logs.status='sent' then null else excluded.error_message end,
    hr_event_id=coalesce(email_logs.hr_event_id,excluded.hr_event_id),
    subject=coalesce(email_logs.subject,excluded.subject);

create or replace function atomx_hr_private.record_event(p_case public.hr_cases,p_actor uuid,p_action text,p_comment text default null,p_notify boolean default true)
returns uuid language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_event uuid; v_name text; v_role text; v_title text; v_message text; v_rec record;
begin
  select full_name,role::text into v_name,v_role from public.profiles where id=p_actor;
  insert into public.hr_case_events(case_id,actor_id,actor_name,actor_role,action,comment,snapshot)
  values(p_case.id,p_actor,coalesce(v_name,'Sistemi'),coalesce(v_role,'system'),p_action,p_comment,to_jsonb(p_case)) returning id into v_event;
  if not p_notify then return v_event; end if;
  v_title := case p_case.kind when 'report' then 'Raporti ditor' when 'leave' then 'Kërkesa për pushim' when 'equipment' then 'Kërkesa për pajisje' else 'Masa disiplinore' end;
  v_message := case p_action when 'approve' then 'Aprovuar' when 'reject' then 'Refuzuar' when 'return' then 'Kthyer për përmirësim' when 'escalate' then 'Dërguar te Drejtori' when 'resubmitted' then 'Ridërguar për shqyrtim' when 'start_review' then 'Në shqyrtim' else 'Dorëzuar për shqyrtim' end;
  v_message := p_case.employee_name || ': ' || v_message || case when nullif(p_comment,'') is not null then '. '||p_comment else '' end;
  for v_rec in select id from public.profiles where is_active and id<>coalesce(p_actor,'00000000-0000-0000-0000-000000000000'::uuid) and (
    id=p_case.employee_id
    or (p_action in ('submitted','resubmitted','escalate') and role::text=case when p_case.stage='director' then 'owner' else 'manager' end)
    or (p_case.kind='disciplinary' and p_action='return' and role='manager')
  ) loop
    insert into public.notifications(user_id,title,message) values(v_rec.id,v_title,v_message);
  end loop;
  return v_event;
end $$;
revoke all on function atomx_hr_private.record_event(public.hr_cases,uuid,text,text,boolean) from public,anon,authenticated;
grant execute on function atomx_hr_private.record_event(public.hr_cases,uuid,text,text,boolean) to service_role;

-- Preserve audit snapshots without blocking the existing authorized staff-delete API.
create or replace function atomx_hr_private.retire_employee()
returns trigger language plpgsql security definer set search_path=pg_catalog,public as $$
declare c public.hr_cases;
begin
  for c in update public.hr_cases set state=case when state in ('approved','rejected','cancelled') then state else 'cancelled' end,revision=revision+1,updated_at=now() where employee_id=old.id returning * loop
    perform atomx_hr_private.record_event(c,null,'account_deleted','Llogaria e punëtorit është fshirë; historiku ruhet.',false);
  end loop;
  return old;
end$$;
revoke all on function atomx_hr_private.retire_employee() from public,anon,authenticated;

-- Permanent process: direct updates/deletes must use the controlled RPCs.
create or replace function atomx_hr_private.guard_source()
returns trigger language plpgsql security invoker set search_path=pg_catalog,public as $$
begin
  if current_user in ('postgres','service_role','supabase_admin') then return coalesce(new,old); end if;
  if tg_op in ('UPDATE','DELETE') then raise exception 'Përdor veprimin e shqyrtimit/ridërgimit në aplikacion.' using errcode='42501'; end if;
  if new.employee_id is distinct from auth.uid() then raise exception 'Nuk lejohet dorëzimi për përdorues tjetër.' using errcode='42501'; end if;
  if tg_table_name='daily_reports' and (new.status::text<>'submitted' or to_jsonb(new)->>'reviewed_by' is not null or to_jsonb(new)->>'reviewed_at' is not null) then raise exception 'Status i pavlefshëm.' using errcode='42501'; end if;
  if tg_table_name='leave_requests' and (new.status::text<>'pending' or to_jsonb(new)->>'approved_by' is not null or to_jsonb(new)->>'approved_at' is not null) then raise exception 'Status i pavlefshëm.' using errcode='42501'; end if;
  return new;
end $$;
revoke all on function atomx_hr_private.guard_source() from public,anon,authenticated;

create or replace function atomx_hr_private.guard_profile()
returns trigger language plpgsql security invoker set search_path=pg_catalog,public as $$
declare r text;
begin
  if current_user in ('postgres','service_role','supabase_admin') then return new; end if;
  if new.role is distinct from old.role or new.is_active is distinct from old.is_active or new.annual_leave_days is distinct from old.annual_leave_days then
    r:=public.current_user_role()::text;
    if auth.uid()=old.id or r is null or (r<>'owner' and not (r='manager' and old.role='user' and new.role='user')) then raise exception 'Nuk ke leje të ndryshosh rolin ose të drejtat personale.' using errcode='42501'; end if;
  end if;
  return new;
end $$;
revoke all on function atomx_hr_private.guard_profile() from public,anon,authenticated;

create or replace function atomx_hr_private.capture_source()
returns trigger language plpgsql security definer set search_path=pg_catalog,public as $$
declare v_case public.hr_cases; v_kind text; v_name text;
begin
  v_kind := case when tg_table_name='daily_reports' then 'report' else 'leave' end;
  select full_name into v_name from public.profiles where id=new.employee_id and is_active;
  if v_name is null then raise exception 'Profili nuk është aktiv.' using errcode='42501'; end if;
  insert into public.hr_cases(kind,source_id,employee_id,employee_name,created_by,details)
  values(v_kind,new.id,new.employee_id,v_name,new.employee_id,to_jsonb(new)) returning * into v_case;
  perform atomx_hr_private.record_event(v_case,new.employee_id,'submitted');
  return new;
end $$;
revoke all on function atomx_hr_private.capture_source() from public,anon,authenticated;

create or replace function public.hr_review_case(p_actor uuid,p_id uuid,p_revision int,p_action text,p_comment text default '',p_protocol text default null)
returns public.hr_cases language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; r text; n text; v_next text;
begin
  select role::text,full_name into r,n from public.profiles where id=p_actor and is_active;
  select * into c from public.hr_cases where id=p_id for update;
  if not found then raise exception 'Kërkesa nuk u gjet.' using errcode='P0002'; end if;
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
revoke all on function public.hr_review_case(uuid,uuid,int,text,text,text) from public,anon,authenticated;
grant execute on function public.hr_review_case(uuid,uuid,int,text,text,text) to service_role;

create or replace function atomx_hr_private.validate_details(p_kind text,d jsonb)
returns void language plpgsql security invoker set search_path=pg_catalog,public as $$
begin
  if jsonb_typeof(d)<>'object' or octet_length(d::text)>100000 then raise exception 'Të dhëna të pavlefshme.'; end if;
  if p_kind='report' then
    if nullif(trim(d->>'project_name'),'') is null or nullif(trim(d->>'content'),'') is null or nullif(trim(d->>'completed_tasks'),'') is null or nullif(trim(d->>'tomorrow_plan'),'') is null or coalesce(d->>'project_status','') not in ('completed','in_progress','waiting','blocked') or coalesce((d->>'hours_worked')::numeric,-1) not between 0 and 24 then raise exception 'Plotëso fushat e detyrueshme dhe orët 0–24.'; end if;
  elsif p_kind='leave' then
    if coalesce(d->>'leave_type','') not in ('annual','sick','unpaid','other') or (d->>'start_date')::date is null or (d->>'end_date')::date is null or (d->>'end_date')::date <= (d->>'start_date')::date then raise exception 'Periudhë e pavlefshme; fundi është dita e kthimit.'; end if;
  elsif p_kind='equipment' then
    if coalesce(d->>'equipment_type','') not in ('laptop','other') or (d->>'request_date')::date is null or nullif(trim(d->>'reason'),'') is null or (d->>'equipment_type'='other' and nullif(trim(d->>'description'),'') is null) then raise exception 'Plotëso pajisjen, datën dhe arsyen.'; end if;
  elsif p_kind='disciplinary' then
    if coalesce(d->>'action_type','') not in ('warning','written_warning','suspension','other') or (d->>'incident_date')::date is null or nullif(trim(d->>'reason'),'') is null then raise exception 'Plotëso llojin, datën e ngjarjes dhe arsyen.'; end if;
    if d->>'action_type'='suspension' and ((d->>'start_date')::date is null or (d->>'end_date')::date is null or (d->>'end_date')::date < (d->>'start_date')::date) then raise exception 'Periudha e suspendimit nuk është valide.'; end if;
  else raise exception 'Lloj i pavlefshëm.'; end if;
end $$;
revoke all on function atomx_hr_private.validate_details(text,jsonb) from public,anon,authenticated;
grant execute on function atomx_hr_private.validate_details(text,jsonb) to service_role;

create or replace function public.hr_create_case(p_actor uuid,p_kind text,p_details jsonb)
returns public.hr_cases language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; r text; v_employee uuid; v_name text;
begin
  select role::text into r from public.profiles where id=p_actor and is_active;
  if r is null then raise exception 'Nuk ke qasje.' using errcode='42501'; end if;
  if p_kind not in ('equipment','disciplinary') then raise exception 'Lloj i pavlefshëm.'; end if;
  perform atomx_hr_private.validate_details(p_kind,p_details);
  if p_kind='disciplinary' then
    if r<>'manager' then raise exception 'Vetëm HR regjistron masën.' using errcode='42501'; end if;
    v_employee:=(p_details->>'employee_id')::uuid;
  else v_employee:=p_actor; end if;
  select full_name into v_name from public.profiles where id=v_employee and is_active;
  if v_name is null then raise exception 'Punëtori nuk u gjet.'; end if;
  if not exists(select 1 from public.profiles where is_active and id<>v_employee and role::text=case when p_kind='disciplinary' then 'owner' else 'manager' end) then raise exception 'Nuk ka shqyrtues tjetër aktiv për këtë kërkesë.'; end if;
  insert into public.hr_cases(kind,source_id,employee_id,employee_name,created_by,stage,details)
  values(p_kind,gen_random_uuid(),v_employee,v_name,p_actor,case when p_kind='disciplinary' then 'director' else 'hr' end,p_details) returning * into c;
  perform atomx_hr_private.record_event(c,p_actor,'submitted'); return c;
end $$;
revoke all on function public.hr_create_case(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.hr_create_case(uuid,text,jsonb) to service_role;

create or replace function public.hr_resubmit_case(p_actor uuid,p_id uuid,p_revision int,p_details jsonb)
returns public.hr_cases language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; r text; d jsonb;
begin
  select role::text into r from public.profiles where id=p_actor and is_active;
  select * into c from public.hr_cases where id=p_id for update;
  if not found then raise exception 'Kërkesa nuk u gjet.' using errcode='P0002'; end if;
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
revoke all on function public.hr_resubmit_case(uuid,uuid,int,jsonb) from public,anon,authenticated;
grant execute on function public.hr_resubmit_case(uuid,uuid,int,jsonb) to service_role;

create or replace function public.hr_register_file(p_actor uuid,p_id uuid,p_revision int,p_file uuid,p_name text,p_path text,p_mime text,p_size int)
returns void language plpgsql security invoker set search_path=pg_catalog,public as $$
declare c public.hr_cases; n text;
begin
  select full_name into n from public.profiles where id=p_actor and role='manager' and is_active;
  if n is null then raise exception 'Vetëm HR ngarkon dokumente.' using errcode='42501'; end if;
  select * into c from public.hr_cases where id=p_id for update;
  if not found then raise exception 'Kërkesa nuk u gjet.' using errcode='P0002'; end if;
  if c.revision is distinct from p_revision or c.kind<>'disciplinary' or c.state not in ('submitted','returned') then raise exception 'Gjendja ndryshoi. Rifresko kërkesën.' using errcode='PT409'; end if;
  if p_path<>p_id::text||'/'||p_file::text or p_mime not in ('application/pdf','image/jpeg','image/png') or p_size not between 1 and 10485760 then raise exception 'Dokument i pavlefshëm.'; end if;
  insert into public.disciplinary_documents(id,case_id,file_name,storage_path,mime_type,file_size,uploaded_by)values(p_file,p_id,p_name,p_path,p_mime,p_size,p_actor);
  update public.hr_cases set revision=revision+1,updated_at=now() where id=p_id returning * into c;
  insert into public.hr_case_events(case_id,actor_id,actor_name,actor_role,action,comment,snapshot)values(c.id,p_actor,n,'manager','file_added',p_name,to_jsonb(c)||jsonb_build_object('attachment',jsonb_build_object('id',p_file,'file_name',p_name,'mime_type',p_mime,'file_size',p_size)));
end$$;
revoke all on function public.hr_register_file(uuid,uuid,int,uuid,text,text,text,int) from public,anon,authenticated;
grant execute on function public.hr_register_file(uuid,uuid,int,uuid,text,text,text,int) to service_role;


-- Backfill without modifying original data or sending historical notifications/emails.
insert into public.hr_cases(kind,source_id,employee_id,employee_name,created_by,state,details,created_at,updated_at)
select 'report',r.id,r.employee_id,p.full_name,r.employee_id,'legacy',to_jsonb(r),r.created_at,coalesce(r.updated_at,r.created_at)
from public.daily_reports r join public.profiles p on p.id=r.employee_id on conflict(kind,source_id) do nothing;
insert into public.hr_cases(kind,source_id,employee_id,employee_name,created_by,state,details,created_at,updated_at)
select 'leave',r.id,r.employee_id,p.full_name,r.employee_id,case when r.status='pending' then 'submitted' else r.status::text end,to_jsonb(r),r.created_at,r.created_at
from public.leave_requests r join public.profiles p on p.id=r.employee_id on conflict(kind,source_id) do nothing;
insert into public.hr_case_events(case_id,actor_name,action,snapshot)
select c.id,'Sistemi','imported',to_jsonb(c) from public.hr_cases c where not exists(select 1 from public.hr_case_events e where e.case_id=c.id);

-- No CASCADE: unexpected dependencies abort the entire transaction.
drop function public.hr_claim_emails(int);
drop table public.hr_email_outbox;
drop function atomx_hr_private.enabled();
drop table public.hr_workflow_settings;
notify pgrst,'reload schema';
commit;

