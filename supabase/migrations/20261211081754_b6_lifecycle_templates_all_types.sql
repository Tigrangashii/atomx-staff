begin;
set local lock_timeout = '5s';

-- Default lifecycle templates for the five project types that had none.
-- Reference data only; the Director can edit phases and deliverables per project.
with t(code, project_type, name) as (values
  ('rnd_default', 'internal_rnd', 'Kërkim dhe zhvillim'),
  ('maintenance_default', 'maintenance_support', 'Mirëmbajtje dhe mbështetje'),
  ('partnership_default', 'strategic_partnership', 'Partneritet strategjik'),
  ('operations_default', 'internal_operations', 'Operacione të brendshme'),
  ('marketing_default', 'marketing_campaign', 'Fushatë marketingu')
)
insert into public.lifecycle_templates (code, project_type, name)
select code, project_type, name from t
on conflict (code) do nothing;

with p(code, position, name, deliverables) as (values
  ('rnd_default', 1, 'Pyetja dhe hipoteza', array['Problemi i përshkruar','Hipoteza e matshme','Kriteret e suksesit']),
  ('rnd_default', 2, 'Hulumtimi', array['Burimet e shqyrtuara','Alternativat e krahasuara']),
  ('rnd_default', 3, 'Prototipi', array['Prototipi funksional','Rreziqet teknike të identifikuara']),
  ('rnd_default', 4, 'Eksperimenti dhe matja', array['Rezultatet e matura','Reagimet e përdoruesve']),
  ('rnd_default', 5, 'Vendimi', array['Raporti i përfundimeve','Vendimi: vazhdo, ndrysho ose ndal']),
  ('maintenance_default', 1, 'Marrja në dorëzim', array['Marrëveshja e mbështetjes','Qasjet dhe dokumentacioni','Kohët e përgjigjes të dakorduara']),
  ('maintenance_default', 2, 'Monitorimi', array['Monitorimi aktiv','Backup i verifikuar']),
  ('maintenance_default', 3, 'Mbështetja e vazhdueshme', array['Kërkesat e regjistruara dhe të zgjidhura','Përditësimet e sigurisë']),
  ('maintenance_default', 4, 'Rishikimi periodik', array['Raporti për klientin','Kënaqësia e klientit']),
  ('maintenance_default', 5, 'Rinovimi ose mbyllja', array['Vendimi për rinovim','Dorëzimi i qasjeve nëse mbyllet']),
  ('partnership_default', 1, 'Identifikimi', array['Profili i partnerit','Përfitimi i pritur']),
  ('partnership_default', 2, 'Negocimi', array['Kushtet e propozuara','Rreziqet ligjore dhe financiare']),
  ('partnership_default', 3, 'Marrëveshja', array['Marrëveshja e nënshkruar','Përgjegjësit nga të dy palët']),
  ('partnership_default', 4, 'Zbatimi', array['Plani i përbashkët','Rezultatet e para']),
  ('partnership_default', 5, 'Vlerësimi', array['Rezultatet kundrejt pritjeve','Vendimi për vazhdim']),
  ('operations_default', 1, 'Nevoja', array['Problemi operacional','Kush preket']),
  ('operations_default', 2, 'Planifikimi', array['Plani dhe afatet','Buxheti']),
  ('operations_default', 3, 'Zbatimi', array['Procesi i ri në përdorim','Stafi i informuar']),
  ('operations_default', 4, 'Verifikimi', array['A u zgjidh problemi','Dokumentimi i procesit']),
  ('marketing_default', 1, 'Objektivi dhe audienca', array['Objektivi i matshëm','Audienca e synuar']),
  ('marketing_default', 2, 'Mesazhi dhe materialet', array['Mesazhi kryesor','Materialet e aprovuara']),
  ('marketing_default', 3, 'Buxheti dhe kanalet', array['Buxheti i aprovuar','Kanalet dhe orari']),
  ('marketing_default', 4, 'Ekzekutimi', array['Fushata e publikuar','Ndjekja javore']),
  ('marketing_default', 5, 'Matja e rezultateve', array['Kontaktet dhe klientët e fituar','Kostoja për klient','Mësimet për fushatën tjetër'])
)
insert into public.lifecycle_template_phases (template_id, position, name, deliverables)
select t.id, p.position, p.name, p.deliverables
from p join public.lifecycle_templates t on t.code = p.code
on conflict (template_id, position) do nothing;
commit;
