-- dev_demo_seed: example data for testing on AtomXStaff DEV only. NEVER run on production.
-- All figures are invented examples. Goes through the application RPCs, so every
-- business rule and audit entry applies. Runs as one transaction; refuses to run twice.
do $seed$
declare
  o uuid; hr uuid; u uuid;
  framic uuid; portal uuid;
  d_eng uuid; d_ops uuid; d_mgmt uuid;
  y26 uuid; q4 uuid; q1 uuid;
  obj jsonb; kr jsonb; ms jsonb; obj_company uuid; obj_product uuid; obj_hr uuid;
  m1 uuid; m2 uuid; m3 uuid; m4 uuid; m5 uuid; p1 uuid; p2 uuid; p3 uuid;
  epic uuid; t uuid; c uuid; r record; ph record; dl record; s text;
  rev int;
begin
  select id into o from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into hr from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into u from public.profiles where role='user' and is_active order by created_at limit 1;
  if o is null or hr is null or u is null then raise exception 'Duhen Drejtori, HR dhe një punonjës.'; end if;
  if exists (select 1 from public.projects where name = 'Framic') then
    raise exception 'Të dhënat shembull janë shtuar tashmë.';
  end if;

  ------------------------------------------------------------------ staff and capacity
  d_eng := (public.capacity_save_department(o, 'Inxhinieri')->>'id')::uuid;
  d_ops := (public.capacity_save_department(o, 'Operacione dhe HR')->>'id')::uuid;
  d_mgmt := (public.capacity_save_department(o, 'Menaxhment')->>'id')::uuid;
  perform public.capacity_save_person(o, u, d_eng, 40, array[1,2,3,4,5]::smallint[]);
  perform public.capacity_save_person(o, hr, d_ops, 40, array[1,2,3,4,5]::smallint[]);
  perform public.capacity_save_person(o, o, d_mgmt, 40, array[1,2,3,4,5]::smallint[]);
  perform public.capacity_set_skill(o, u, 'Vue / Nuxt', 4::smallint);
  perform public.capacity_set_skill(o, u, 'PostgreSQL', 3::smallint);
  perform public.capacity_set_skill(o, hr, 'Rekrutim', 5::smallint);
  perform public.capacity_set_skill(o, hr, 'Marketing', 3::smallint);
  perform public.capacity_set_skill(o, o, 'Shitje', 4::smallint);
  insert into public.official_holidays (name, holiday_date, created_by)
  select v.n, v.d, o from (values ('Krishtlindjet', date '2026-12-25'), ('Viti i Ri', date '2027-01-01')) v(n, d)
  where not exists (select 1 from public.official_holidays h where h.holiday_date = v.d);

  ------------------------------------------------------------------ projects
  insert into public.projects (name, description, detailed_description, created_by) values
    ('Framic', 'Produkti ynë SaaS për menaxhimin e kornizave dhe porosive.',
     'Platformë me abonim mujor për biznese të vogla. Faza aktuale: zhvillimi i MVP-së dhe beta e mbyllur.', o)
    returning id into framic;
  insert into public.projects (name, description, detailed_description, created_by) values
    ('Portali i klientit – Alpina AG', 'Portal porosie për një klient në Zvicër.',
     'Projekt softueri me kontratë fikse. Dorëzimi final në janar 2027.', o)
    returning id into portal;
  insert into public.project_assignments (project_id, user_id, assigned_by)
  values (framic, u, o), (framic, hr, o), (portal, u, o), (portal, hr, o);
  perform public.project_set_type(o, framic, 'internal_saas');
  perform public.project_set_type(o, portal, 'client_software');

  ------------------------------------------------------------------ strategy
  perform public.okr_save_company_profile(o,
    (select revision from public.company_profile where id=1),
    'Të ndërtojmë produkte softuerike që bizneset në Ballkan dhe DACH i përdorin çdo ditë.',
    'Dorëzojmë softuer të besueshëm, me ekip të vogël dhe procese të qarta.', 'EUR');
  y26 := (public.okr_save_period(o, null, 'annual', '2026', '2026-01-01', '2026-12-31', null)->>'id')::uuid;
  q4 := (public.okr_save_period(o, null, 'quarter', 'Q4 2026', '2026-10-01', '2026-12-31', y26)->>'id')::uuid;
  q1 := (public.okr_save_period(o, null, 'quarter', 'Q1 2027', '2027-01-01', '2027-03-31', null)->>'id')::uuid;

  obj := public.okr_save_objective(o, null, 0, jsonb_build_object('period_id', q4, 'level','company', 'owner_id', o,
    'title','Framic fillon të sjellë të ardhura të qëndrueshme', 'confidence', 0.7,
    'description','Nga beta e mbyllur te klientët që paguajnë çdo muaj.'));
  obj_company := (obj->>'id')::uuid;
  kr := public.okr_save_key_result(o, null, 0, jsonb_build_object('objective_id', obj_company, 'owner_id', u,
    'title','Klientë që paguajnë', 'metric_kind','number', 'unit','klientë', 'direction','increase',
    'baseline', 0, 'target', 100, 'due_on','2026-12-31', 'weight', 2), null);
  ms := public.okr_save_key_result(o, null, 0, jsonb_build_object('objective_id', obj_company, 'owner_id', hr,
    'title','Të ardhura mujore të përsëritura (MRR)', 'metric_kind','currency', 'currency','EUR', 'direction','increase',
    'baseline', 0, 'target', 3000, 'due_on','2026-12-31'), null);
  perform public.okr_save_key_result(o, null, 0, jsonb_build_object('objective_id', obj_company, 'owner_id', hr,
    'title','Largimi mujor i klientëve nën 5%', 'metric_kind','percent', 'direction','at_most',
    'target', 5, 'due_on','2026-12-31'), null);
  perform public.okr_set_objective_status(o, obj_company, 0, 'active', null);
  perform public.okr_review_measurement(o, (public.okr_submit_measurement(u, (kr->>'id')::uuid, 62, '2026-11-30',
    'Raporti i abonimeve, gjendja më 30 nëntor.', null)->>'id')::uuid, 0, 'verify', null);
  perform public.okr_submit_measurement(u, (kr->>'id')::uuid, 74, '2026-12-08', 'Raporti i abonimeve, java e parë e dhjetorit.', null);
  perform public.okr_review_measurement(o, (public.okr_submit_measurement(hr, (ms->>'id')::uuid, 2030, '2026-11-30',
    'Faturat e abonimeve për nëntor.', null)->>'id')::uuid, 0, 'verify', null);

  obj := public.okr_save_objective(o, null, 0, jsonb_build_object('period_id', q4, 'level','product', 'owner_id', u,
    'project_id', framic, 'parent_id', obj_company, 'title','Versioni 1.0 i Framic gati për lansim', 'confidence', 0.6));
  obj_product := (obj->>'id')::uuid;
  kr := public.okr_save_key_result(o, null, 0, jsonb_build_object('objective_id', obj_product, 'owner_id', u,
    'title','Funksionalitete të përfunduara', 'metric_kind','number', 'unit','features', 'direction','increase',
    'baseline', 0, 'target', 12), null);
  perform public.okr_set_objective_status(o, obj_product, 0, 'active', null);
  perform public.okr_review_measurement(o, (public.okr_submit_measurement(u, (kr->>'id')::uuid, 8, '2026-12-04',
    'Lista e features në sprint review.', null)->>'id')::uuid, 0, 'verify', null);

  obj := public.okr_save_objective(o, null, 0, jsonb_build_object('period_id', q4, 'level','department', 'owner_id', hr,
    'department_id', d_ops, 'title','Ekipi gati për rritjen e vitit 2027'));
  obj_hr := (obj->>'id')::uuid;
  kr := public.okr_save_key_result(o, null, 0, jsonb_build_object('objective_id', obj_hr, 'owner_id', hr,
    'title','Trajnime të mbajtura', 'metric_kind','number', 'unit','trajnime', 'direction','increase',
    'baseline', 0, 'target', 6), null);
  perform public.okr_set_objective_status(o, obj_hr, 0, 'active', null);
  perform public.okr_review_measurement(o, (public.okr_submit_measurement(hr, (kr->>'id')::uuid, 4, '2026-12-01',
    'Regjistri i trajnimeve.', null)->>'id')::uuid, 0, 'verify', null);

  perform public.okr_save_objective(o, null, 0, jsonb_build_object('period_id', q1, 'level','company', 'owner_id', o,
    'title','Hyrja e Framic në tregun zviceran'));

  perform public.project_link_objective(o, framic, obj_company, 'Burimi kryesor i të ardhurave.');
  perform public.project_link_objective(o, framic, obj_product, null);

  ------------------------------------------------------------------ lifecycle
  perform public.lifecycle_apply_template(o, framic, (select id from public.lifecycle_templates where code='product_v1'));
  for ph in select * from public.project_phases where project_id = framic and position <= 6 order by position loop
    perform public.lifecycle_save_phase(o, ph.id, 0, jsonb_build_object(
      'name', ph.name, 'owner_id', case when ph.position in (4,5) then u when ph.position in (2,6) then hr else o end,
      'planned_start', (date '2026-06-01' + (ph.position-1)*35)::text,
      'planned_end', (case when ph.position = 5 then date '2026-12-05' when ph.position = 6 then date '2027-01-15'
                           else date '2026-06-01' + ph.position*35 end)::text,
      'success_criteria', 'Të gjitha dorëzimet me evidencë dhe aprovim nga Drejtori.',
      'approved_budget', (array[1000,2500,1500,4000,18000,5000])[ph.position], 'currency','EUR',
      'actual_cost', case when ph.position <= 5 then (array[900,2700,1400,4200,15500])[ph.position] end));
    if ph.position <= 5 then
      perform public.lifecycle_set_phase_status(o, ph.id, 1, 'in_progress', null);
      for dl in select * from public.project_phase_deliverables where phase_id = ph.id
                and (ph.position <= 4 or position <= 3) order by position loop
        perform public.lifecycle_set_deliverable(o, dl.id, 0, true, 'Dokumentuar në materialet e projektit.', null);
      end loop;
      if ph.position <= 4 then perform public.lifecycle_set_phase_status(o, ph.id, 2, 'completed', null); end if;
    end if;
  end loop;
  perform public.lifecycle_decide(o, framic, 'proceed', 'Beta po ecën mirë; vazhdojmë drejt lansimit në dhjetor.');
  select id into p3 from public.project_phases where project_id = framic and position = 5;

  perform public.lifecycle_apply_template(o, portal, (select id from public.lifecycle_templates where code='client_v1'));
  for ph in select * from public.project_phases where project_id = portal and position <= 8 order by position loop
    perform public.lifecycle_save_phase(o, ph.id, 0, jsonb_build_object('name', ph.name,
      'owner_id', case when ph.position = 8 then u else o end,
      'planned_start', (date '2026-09-01' + (ph.position-1)*12)::text,
      'planned_end', (case when ph.position = 8 then date '2026-12-31' else date '2026-09-01' + ph.position*12 end)::text));
    perform public.lifecycle_set_phase_status(o, ph.id, 1, 'in_progress', null);
    if ph.position <= 7 then
      for dl in select * from public.project_phase_deliverables where phase_id = ph.id loop
        perform public.lifecycle_set_deliverable(o, dl.id, 0, true, 'Konfirmuar me klientin.', null);
      end loop;
      perform public.lifecycle_set_phase_status(o, ph.id, 2, 'completed', null);
    end if;
  end loop;

  ------------------------------------------------------------------ roadmap
  m1 := (public.roadmap_save_milestone(o, framic, null, 0, jsonb_build_object('title','Dizajni i aprovuar','owner_id',u,'planned_date','2026-10-15'), null)->>'id')::uuid;
  m2 := (public.roadmap_save_milestone(o, framic, null, 0, jsonb_build_object('title','API dhe autentikimi','owner_id',u,'planned_date','2026-11-15','depends_on',jsonb_build_array(m1)), null)->>'id')::uuid;
  m3 := (public.roadmap_save_milestone(o, framic, null, 0, jsonb_build_object('title','Beta e mbyllur me 10 klientë','owner_id',hr,'phase_id',p3,'planned_date','2026-12-05','depends_on',jsonb_build_array(m2)), null)->>'id')::uuid;
  m4 := (public.roadmap_save_milestone(o, framic, null, 0, jsonb_build_object('title','Lansimi publik v1.0','owner_id',o,'planned_date','2026-12-20','depends_on',jsonb_build_array(m3)), null)->>'id')::uuid;
  m5 := (public.roadmap_save_milestone(o, framic, null, 0, jsonb_build_object('title','100 klientë që paguajnë','owner_id',hr,'planned_date','2027-02-15','depends_on',jsonb_build_array(m4)), null)->>'id')::uuid;
  perform public.roadmap_set_milestone_status(o, m1, 0, 'completed', 'Figma e aprovuar.');
  perform public.roadmap_set_milestone_status(o, m2, 0, 'completed', 'API në staging, testet kalojnë.');
  perform public.roadmap_set_milestone_status(o, m3, 0, 'in_progress', null);
  perform public.roadmap_approve_baseline(o, framic, null);
  perform public.roadmap_save_milestone(o, framic, m5, 0, jsonb_build_object('title','100 klientë që paguajnë','owner_id',hr,'planned_date','2027-02-28','depends_on',jsonb_build_array(m4)),
    'Fushata e marketingut nis dy javë më vonë.');

  p1 := (public.roadmap_save_milestone(o, portal, null, 0, jsonb_build_object('title','Prototipi i aprovuar nga klienti','owner_id',u,'planned_date','2026-11-20'), null)->>'id')::uuid;
  p2 := (public.roadmap_save_milestone(o, portal, null, 0, jsonb_build_object('title','Versioni për testim','owner_id',u,'planned_date','2026-12-18','depends_on',jsonb_build_array(p1)), null)->>'id')::uuid;
  perform public.roadmap_save_milestone(o, portal, null, 0, jsonb_build_object('title','Dorëzimi final','owner_id',o,'planned_date','2027-01-30','depends_on',jsonb_build_array(p2)), null);
  perform public.roadmap_set_milestone_status(o, p1, 0, 'completed', 'Aprovim me email nga klienti.');
  perform public.roadmap_approve_baseline(o, portal, null);

  ------------------------------------------------------------------ tasks
  epic := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','epic','category','development','priority','high','title','Moduli i pagesave'))->>'id')::uuid;

  -- 1. employee, in progress, with criteria and hours
  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','development','priority','high',
    'title','Integrimi i pagesave me Stripe','description','Checkout për abonimet mujore dhe vjetore.','parent_id',epic,'milestone_id',m3,
    'assignee_id',u,'reviewer_id',hr,'estimated_hours',16,'planned_start','2026-12-07','due_date','2026-12-12'))->>'id')::uuid;
  c := (public.work_set_criterion(o, t, null, 'Pagesa e suksesshme aktivizon abonimin', true, false)->>'id')::uuid;
  perform public.work_set_criterion(o, t, null, 'Pagesa e dështuar shfaq mesazh të qartë', true, false);
  perform public.work_set_criterion(o, t, null, 'Fatura dërgohet me email', true, false);
  perform public.work_move_item(u, t, 0, 'ready', null);
  perform public.work_move_item(u, t, 1, 'in_progress', null);
  perform public.work_set_criterion(u, t, c, null, null, true);
  perform public.work_update_progress(u, t, 2, jsonb_build_object('actual_hours',9,'remaining_hours',7));
  perform public.work_add_comment(u, t, 'Checkout punon në test mode. Mbetet webhook-u për pagesat e dështuara.');
  perform public.work_add_comment(hr, t, 'Mirë. Kontrollo edhe rastin kur karta skadon.');

  -- 2. employee, waiting for the Director's review
  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','development','priority','medium',
    'title','Faqja e abonimeve','parent_id',epic,'milestone_id',m3,'assignee_id',u,'reviewer_id',o,'estimated_hours',10,'due_date','2026-12-11'))->>'id')::uuid;
  rev := 0;
  foreach s in array array['ready','in_progress','code_review'] loop
    perform public.work_move_item(u, t, rev, s, null); rev := rev + 1;
  end loop;
  perform public.work_update_progress(u, t, rev, jsonb_build_object('actual_hours',9,'remaining_hours',1));

  -- 3. employee, overdue and blocked on the manager
  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','bug','priority','urgent',
    'title','Kyçja dështon në Safari (iPhone)','assignee_id',u,'reviewer_id',o,'estimated_hours',6,'due_date','2026-12-09'))->>'id')::uuid;
  perform public.work_move_item(u, t, 0, 'ready', null);
  perform public.work_move_item(u, t, 1, 'in_progress', null);
  perform public.work_update_progress(u, t, 2, jsonb_build_object('actual_hours',3,'remaining_hours',4,
    'blocked_reason','Duhet një iPhone për ta riprodhuar gabimin','blocker_owner_id',hr));
  perform public.work_add_comment(u, t, 'Në simulator nuk shfaqet, vetëm në pajisje reale.');

  -- 4. employee, design waiting for the manager's review
  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','design','priority','medium',
    'title','Dizajni i emailave të regjistrimit','assignee_id',u,'reviewer_id',hr,'estimated_hours',6,'due_date','2026-12-14'))->>'id')::uuid;
  perform public.work_move_item(u, t, 0, 'ready', null);
  perform public.work_move_item(u, t, 1, 'in_progress', null);
  perform public.work_move_item(u, t, 2, 'review', null);

  -- 5, 6. employee, upcoming
  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','documentation','priority','low',
    'title','Dokumentimi i API-së','assignee_id',u,'estimated_hours',8,'due_date','2026-12-18'))->>'id')::uuid;
  perform public.work_move_item(u, t, 0, 'ready', null);
  perform public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','quality_assurance','priority','medium',
    'title','Testet automatike për regjistrimin','assignee_id',u,'estimated_hours',12));

  -- 7. employee, finished
  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','design','priority','medium',
    'title','Skema e bazës së të dhënave','assignee_id',u,'reviewer_id',o,'estimated_hours',8))->>'id')::uuid;
  perform public.work_move_item(u, t, 0, 'ready', null);
  perform public.work_move_item(u, t, 1, 'in_progress', null);
  perform public.work_move_item(u, t, 2, 'review', null);
  perform public.work_move_item(o, t, 3, 'done', 'Skema u rishikua dhe u aplikua.');

  -- manager's tasks
  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','customer_support','priority','high',
    'title','Intervista me 10 klientët beta','milestone_id',m3,'assignee_id',hr,'reviewer_id',o,'estimated_hours',14,'due_date','2026-12-12'))->>'id')::uuid;
  perform public.work_set_criterion(o, t, null, 'Së paku 10 intervista të dokumentuara', true, false);
  perform public.work_move_item(hr, t, 0, 'ready', null);
  perform public.work_move_item(hr, t, 1, 'in_progress', null);
  perform public.work_update_progress(hr, t, 2, jsonb_build_object('actual_hours',8,'remaining_hours',6));

  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','marketing','priority','high',
    'title','Fushata e lansimit në rrjete sociale','milestone_id',m4,'assignee_id',hr,'estimated_hours',20,'planned_start','2026-12-14','due_date','2026-12-19'))->>'id')::uuid;
  perform public.work_move_item(hr, t, 0, 'ready', null);

  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','administration','priority','medium',
    'title','Kontratat për dy praktikantët','assignee_id',hr,'reviewer_id',o,'estimated_hours',5,'due_date','2026-12-15'))->>'id')::uuid;
  perform public.work_move_item(hr, t, 0, 'ready', null);
  perform public.work_move_item(hr, t, 1, 'in_progress', null);

  t := (public.work_save_item(o, portal, null, 0, jsonb_build_object('item_type','task','category','sales','priority','high',
    'title','Oferta për fazën e dytë me Alpina AG','assignee_id',hr,'reviewer_id',o,'estimated_hours',6,'due_date','2026-12-11'))->>'id')::uuid;
  perform public.work_move_item(hr, t, 0, 'ready', null);
  perform public.work_move_item(hr, t, 1, 'in_progress', null);
  perform public.work_move_item(hr, t, 2, 'review', null);

  -- Director, due today; and one task nobody owns yet
  t := (public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','strategic','priority','high',
    'title','Aprovimi i çmimeve për 2027','assignee_id',o,'estimated_hours',3,'due_date','2026-12-10'))->>'id')::uuid;
  perform public.work_move_item(o, t, 0, 'ready', null);
  perform public.work_save_item(o, framic, null, 0, jsonb_build_object('item_type','task','category','devops','priority','high',
    'title','Backup automatik i bazës së prodhimit','estimated_hours',6,'due_date','2026-12-22'));

  t := (public.work_save_item(o, portal, null, 0, jsonb_build_object('item_type','task','category','development','priority','medium',
    'title','Ekrani i raporteve për klientin','milestone_id',p2,'assignee_id',u,'reviewer_id',o,'estimated_hours',24,'due_date','2026-12-17'))->>'id')::uuid;
  perform public.work_move_item(u, t, 0, 'ready', null);
  perform public.work_move_item(u, t, 1, 'in_progress', null);
  perform public.work_update_progress(u, t, 2, jsonb_build_object('actual_hours',6,'remaining_hours',18));

  ------------------------------------------------------------------ allocations (employee deliberately over 100%)
  perform public.capacity_add_allocation(o, u, framic, 70::smallint, '2026-12-07', '2027-01-31');
  perform public.capacity_add_allocation(o, u, portal, 40::smallint, '2026-12-07', '2027-01-31');
  perform public.capacity_add_allocation(o, hr, framic, 50::smallint, '2026-12-07', '2027-01-31');
  perform public.capacity_add_allocation(o, hr, portal, 20::smallint, '2026-12-07', '2027-01-31');
  perform public.capacity_add_allocation(o, o, framic, 30::smallint, '2026-12-07', '2027-01-31');

  ------------------------------------------------------------------ finance
  perform public.finance_save_rate(o, 'CHF', '2026-01-01', 1.06);
  perform public.finance_save_rate(o, 'USD', '2026-01-01', 0.92);
  for r in select * from (values (9, 1450), (10, 1740), (11, 2030)) v(month, mrr) loop
    perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','revenue','category','subscription','stage','paid',
      'amount', r.mrr, 'currency','EUR','entry_date', make_date(2026, r.month, 28), 'paid_on', make_date(2026, r.month, 28),
      'project_id', framic, 'description', 'Abonimet mujore Framic'), null);
    perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','cost','category','salaries','stage','paid',
      'amount', 4500, 'currency','EUR','entry_date', make_date(2026, r.month, 27), 'paid_on', make_date(2026, r.month, 27),
      'description','Pagat e ekipit', 'allocations', jsonb_build_array(
        jsonb_build_object('project_id', framic, 'percent', 60), jsonb_build_object('project_id', portal, 'percent', 30))), null);
    perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','cost','category','infrastructure','stage','paid',
      'amount', 220, 'currency','EUR','entry_date', make_date(2026, r.month, 5), 'paid_on', make_date(2026, r.month, 5),
      'project_id', framic, 'description','Serverët dhe baza e të dhënave', 'counterparty','Supabase / Vercel'), null);
    perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','cost','category','ai_api','stage','paid',
      'amount', 140, 'currency','USD','entry_date', make_date(2026, r.month, 6), 'paid_on', make_date(2026, r.month, 6),
      'project_id', framic, 'description','Përdorimi i AI API'), null);
    perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','cost','category','administration','stage','paid',
      'amount', 650, 'currency','EUR','entry_date', make_date(2026, r.month, 1), 'paid_on', make_date(2026, r.month, 1),
      'description','Qiraja e zyrës'), null);
  end loop;
  perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','revenue','category','project','stage','paid',
    'amount', 6000, 'currency','CHF','entry_date','2026-10-10','paid_on','2026-10-24','project_id', portal,
    'description','Pagesa e parë e kontratës','counterparty','Alpina AG','invoice_number','2026-014'), null);
  perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','revenue','category','project','stage','invoiced',
    'amount', 4000, 'currency','CHF','entry_date','2026-12-01','due_date','2026-12-31','project_id', portal,
    'description','Pagesa e dytë e kontratës','counterparty','Alpina AG','invoice_number','2026-021'), null);
  perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','revenue','category','subscription','stage','invoiced',
    'amount', 2150, 'currency','EUR','entry_date','2026-12-01','project_id', framic,'description','Abonimet e dhjetorit'), null);
  perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','cost','category','marketing','stage','committed',
    'amount', 1200, 'currency','EUR','entry_date','2026-12-15','project_id', framic,'description','Reklamat për lansim'), null);
  perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','cost','category','contractor','stage','accrued',
    'amount', 800, 'currency','EUR','entry_date','2026-12-03','project_id', portal,'description','Dizajner i jashtëm'), null);
  perform public.finance_save_entry(o, null, 0, jsonb_build_object('kind','cost','category','salaries','stage','planned',
    'amount', 4500, 'currency','EUR','entry_date','2026-12-27','description','Pagat e dhjetorit'), null);
  perform public.finance_save_budget(o, 2026, framic, 40000, 'EUR');
  perform public.finance_save_budget(o, 2026, portal, 12000, 'EUR');
  perform public.finance_save_budget(o, 2026, null, 15000, 'EUR');
  perform public.finance_save_balance(o, '2026-12-01', 28000, 'EUR');

  perform public.finance_save_scenario(o, null, 0, jsonb_build_object('name','Framic 2027','project_id', framic,
    'currency','EUR','horizon', 24,
    'assumptions', jsonb_build_object('price',29,'startCustomers',74,'newPerMonth',20,'acquisitionGrowth',3,'maxNewPerMonth',60,
      'marketSize',2000,'churn',4,'cac',60,'fixedMarketing',300,'employees',3,'salary',1500,'employerContribution',10,
      'customersPerEmployee',150,'infraFixed',220,'infraPerCustomer',0.5,'aiPerCustomer',1.2,'paymentFee',3,'salesCommission',0,
      'otherFixed',650,'tax',10,'startingCash',28000,'investment',0,'investmentMonth',0,'collectionDelay',0),
    'variants', jsonb_build_object(
      'conservative', jsonb_build_object('newPerMonth',0.7,'churn',1.3,'price',1,'cac',1.2),
      'optimistic', jsonb_build_object('newPerMonth',1.3,'churn',0.8,'price',1,'cac',0.9))));
end
$seed$;

select (select count(*) from public.projects) projects, (select count(*) from public.objectives) objectives,
  (select count(*) from public.project_phases) phases, (select count(*) from public.milestones) milestones,
  (select count(*) from public.work_items) tasks, (select count(*) from public.finance_entries) finance_entries,
  (select count(*) from public.allocations) allocations,
  (select json_object_agg(p.full_name, n) from (select assignee_id, count(*) n from public.work_items where assignee_id is not null group by 1) x
     join public.profiles p on p.id = x.assignee_id) tasks_per_person;
