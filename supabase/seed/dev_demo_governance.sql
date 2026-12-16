-- dev_demo_governance: example risks and decisions for AtomXStaff DEV only. Invented.
do $seed$
declare o uuid; hr uuid; u uuid; framic uuid; portal uuid; d jsonb;
begin
  select id into o from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into hr from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into u from public.profiles where role='user' and is_active order by created_at limit 1;
  select id into framic from public.projects where name='Framic';
  select id into portal from public.projects where name like 'Portali%';
  if exists (select 1 from public.risks) then raise exception 'Shtuar tashmë.'; end if;

  perform public.gov_save_risk(o, null, 0, jsonb_build_object('category','resource','title','Vetëm një zhvillues për dy projekte',
    'description','Nëse Tigrani mungon, ndalen Framic dhe portali i klientit.','project_id',framic,'owner_id',o,
    'probability',4,'impact',5,'mitigation','Rekruto një zhvillues të dytë deri në shkurt.','review_on','2026-12-20'));
  perform public.gov_save_risk(o, null, 0, jsonb_build_object('category','security','title','Pa backup automatik të bazës së prodhimit',
    'project_id',framic,'owner_id',u,'probability',2,'impact',5,'mitigation','Aktivizo backup ditor dhe provo rikthimin.','review_on','2026-12-15'));
  perform public.gov_save_risk(o, null, 0, jsonb_build_object('category','commercial','title','Kostoja për klient është më e lartë se vlera e tij',
    'project_id',framic,'owner_id',hr,'probability',3,'impact',4,'mitigation','Ndale fushatën në Zvicër derisa të përmirësohet oferta.'));
  perform public.gov_save_risk(o, null, 0, jsonb_build_object('category','financial','title','Vonesë e pagesës së dytë nga Alpina AG',
    'project_id',portal,'owner_id',hr,'probability',2,'impact',3,'mitigation','Kujtesë një javë para afatit.','review_on','2026-12-28'));

  perform public.gov_save_decision(hr, null, 0, jsonb_build_object('title','Punësimi i një zhvilluesi të dytë',
    'context','Tigrani është i alokuar 110% dhe dy projekte varen prej tij.',
    'alternatives','Kontraktor i jashtëm për 3 muaj; ose shtyrja e lansimit.',
    'financial_impact',18000,'currency','EUR','project_id',framic,'owner_id',hr));
  d := public.gov_save_decision(o, null, 0, jsonb_build_object('title','Lansimi i Framic fillimisht vetëm në Kosovë',
    'context','Mbështetja në gjermanisht ende nuk është gati.','alternatives','Lansim i njëkohshëm në Zvicër.','project_id',framic,'owner_id',o));
  perform public.gov_decide(o, (d->>'id')::uuid, 0, 'approved', 'Zvicra shtyhet për Q1 2027.');
end
$seed$;
select (select count(*) from public.risks) risks, (select count(*) from public.management_decisions) decisions;
