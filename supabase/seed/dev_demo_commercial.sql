-- dev_demo_commercial: example sales data for AtomXStaff DEV only. Invented.
do $seed$
declare
  o uuid; hr uuid; framic uuid; ks uuid; ch uuid; basic uuid; pro uuid; pro_ch uuid;
  camp_social uuid; camp_google uuid; lead jsonb; cust uuid; r record; sub jsonb;
begin
  select id into o from public.profiles where role='owner' and is_active order by created_at limit 1;
  select id into hr from public.profiles where role='manager' and is_active order by created_at limit 1;
  select id into framic from public.projects where name='Framic';
  if framic is null then raise exception 'Së pari ekzekuto dev_demo_data.sql.'; end if;
  if exists (select 1 from public.crm_leads) then raise exception 'Të dhënat e shitjeve janë shtuar tashmë.'; end if;

  ks := (public.crm_save_market(o, 'Kosovë')->>'id')::uuid;
  ch := (public.crm_save_market(o, 'Zvicër')->>'id')::uuid;
  basic := (public.crm_save_plan(o, jsonb_build_object('name','Basic','project_id',framic,'market_id',ks,'price_monthly',19,'currency','EUR'))->>'id')::uuid;
  pro := (public.crm_save_plan(o, jsonb_build_object('name','Pro','project_id',framic,'market_id',ks,'price_monthly',29,'currency','EUR'))->>'id')::uuid;
  pro_ch := (public.crm_save_plan(o, jsonb_build_object('name','Pro CH','project_id',framic,'market_id',ch,'price_monthly',49,'currency','CHF'))->>'id')::uuid;
  camp_social := (public.crm_save_campaign(o, null, jsonb_build_object('name','Lansimi në rrjete sociale','project_id',framic,'market_id',ks,'channel','social','starts_on','2026-10-01','spend',600,'currency','EUR'))->>'id')::uuid;
  camp_google := (public.crm_save_campaign(o, null, jsonb_build_object('name','Google Ads Zvicër','project_id',framic,'market_id',ch,'channel','search','starts_on','2026-11-01','spend',900,'currency','CHF'))->>'id')::uuid;

  -- customers: lead won, then subscription
  for r in select * from (values
      ('Korniza Dardania', ks, camp_social, pro,    date '2026-09-05', null::date),
      ('Studio Arta',      ks, camp_social, basic,  date '2026-09-12', null),
      ('Foto Besa',        ks, camp_social, basic,  date '2026-10-03', date '2026-11-20'),
      ('Galeria Prishtina',ks, null::uuid,  pro,    date '2026-09-20', null),
      ('Rahmen Zürich GmbH', ch, camp_google, pro_ch, date '2026-11-10', null),
      ('Atelier Bern',     ch, camp_google, pro_ch, date '2026-11-18', null)
    ) v(name, market, campaign, plan, started, ended) loop
    lead := public.crm_save_lead(o, null, 0, jsonb_build_object('name',r.name,'project_id',framic,'market_id',r.market,
      'campaign_id',r.campaign,'owner_id',hr,'currency', case when r.market = ch then 'CHF' else 'EUR' end));
    perform public.crm_set_lead_stage(o, (lead->>'id')::uuid, 0, 'won', null);
    select id into cust from public.crm_customers where lead_id = (lead->>'id')::uuid;
    sub := public.crm_start_subscription(o, cust, r.plan, r.started);
    if r.ended is not null then
      perform public.crm_end_subscription(o, (sub->>'id')::uuid, r.ended, 'E gjeti të shtrenjtë për përdorimin që kishte');
    end if;
  end loop;

  -- open pipeline
  for r in select * from (values
      ('Korniza Vita',        ks, camp_social, hr, 'new',       29, 'EUR', 'Telefono për herë të parë', date '2026-12-12', 'Valon Krasniqi'),
      ('Printshop Peja',      ks, camp_social, hr, 'contacted', 19, 'EUR', 'Dërgo videon demo',         date '2026-12-08', 'Arben Gashi'),
      ('Bilderrahmen Basel',  ch, camp_google, hr, 'demo',      49, 'CHF', 'Demo online',               date '2026-12-15', 'Anna Meier'),
      ('Galerie Luzern',      ch, camp_google, o,  'proposal',  98, 'CHF', 'Prit përgjigjen për ofertën', date '2026-12-18', 'Peter Keller'),
      ('Dekor Ferizaj',       ks, null::uuid,  o,  'new',       19, 'EUR', 'Dërgo email prezantues',    date '2026-12-14', 'Blerta Hoti')
    ) v(name, market, campaign, owner, stage, value, currency, step, step_on, contact) loop
    lead := public.crm_save_lead(o, null, 0, jsonb_build_object('name',r.name,'contact_name',r.contact,'project_id',framic,
      'market_id',r.market,'campaign_id',r.campaign,'owner_id',r.owner,'value_monthly',r.value,'currency',r.currency,
      'next_step',r.step,'next_step_on',r.step_on));
    if r.stage <> 'new' then
      perform public.crm_set_lead_stage(o, (lead->>'id')::uuid, 0, r.stage, null);
    end if;
  end loop;

  lead := public.crm_save_lead(o, null, 0, jsonb_build_object('name','Mobileria Gjilan','project_id',framic,'market_id',ks,'owner_id',hr,'value_monthly',19));
  perform public.crm_set_lead_stage(o, (lead->>'id')::uuid, 0, 'lost', 'Përdorin tashmë një sistem tjetër');
end
$seed$;

select (select count(*) from public.crm_leads) leads, (select count(*) from public.crm_customers) customers,
  (select count(*) from public.crm_subscriptions where ended_on is null) active_subscriptions;
