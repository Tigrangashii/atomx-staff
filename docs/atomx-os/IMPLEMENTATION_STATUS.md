# IMPLEMENTATION_STATUS

Përditësuar: 2026-12-15. DB: AtomXStaff Dev `ebupoipdgroxvxnexqqj`. **Production nuk është prekur.** Asgjë nuk është lëshuar në prodhim; punimet kryesore janë ende pa commit.

> **Shënim për rindërtimin (2026-12-15).** Dosja `docs/atomx-os` u fshi nga disku (nuk ishte në git). U rikuperua duke ripërsëritur shkrimet e vjetra nga historiku i bisedës. Dokumentet 01–06, 02/03/04/05/06/07/08 dhe plani kryesor janë origjinalet; këtu, seksionet e Fazave B1, E, F, G dhe H, si dhe disa vendime, u rishkruan nga kodi dhe migrimet, jo kopje fjalë për fjalë. Vendimi D-009 nuk u gjet dhe nuk është rindërtuar.

## Faza aktuale
Fazat A–H janë implementuar dhe provuar në DEV (me të dhëna shembull të shënuara). Pas tyre u shtuan: kontratat e klientëve, parashikimi i roadmap-it, raportet javore dhe mujore, kërkimi global, shabllonet, kostot dhe aftësitë, pagesat e pjesshme, takimet, ekipet, gjeneruesi i faturave dhe analiza e rreziqeve me AI (AXI). Pret rishikim nga Drejtori, commit dhe aprovim për prodhim.

## Dokumentet
| Dokumenti | Qëllimi |
|---|---|
| [01-current-system-audit.md](01-current-system-audit.md) | Auditi i verifikuar i repo-s dhe DEV-it |
| [02-gap-analysis.md](02-gap-analysis.md) | Krahasimi aktual↔target me klasifikim |
| [03-target-architecture.md](03-target-architecture.md) | Arkitektura dhe hierarkia target |
| [04-database-evolution.md](04-database-evolution.md) | Rregullat dhe plani i migrimeve |
| [05-implementation-roadmap.md](05-implementation-roadmap.md) | Fazat A–H dhe varësitë |
| [06-testing-and-production-readiness.md](06-testing-and-production-readiness.md) | Testimi dhe portat për prodhim |
| [DECISIONS.md](DECISIONS.md) | Vendimet arkitekturore |
| `02-director-requirements-analysis.md`, `03-functional-feature-catalog.md`, `04-implementation-roadmap.md`, `05-ui-ux-…`, `06-database-evolution-plan.md`, `07-role-permissions-plan.md`, `08-testing-…`, `MASTER_IMPLEMENTATION_PLAN.md` | Drafte të mëparshme planifikimi. Ruhen si referencë (katalogu F01–F14 dhe matrica e lejeve). Dokumentet e mësipërme janë burimi aktual. |

## Faza A: çfarë u bë
| Ndryshimi | Skedari | Verifikimi |
|---|---|---|
| Typecheck kalon (mungonte `redirectOptions.login`) | `nuxt.config.ts` | `npm run typecheck` ✔ |
| Middleware lexon sesionin dhe nuk varet nga ref-i i vonuar. Llogaria joaktive çkyçet dhe i shfaqet mesazh | `app/middleware/auth.ts`, `app/pages/login.vue` | build ✔; `/` pa sesion → 302 `/login` ✔. Rrjedha me llogari joaktive **nuk** u provua në browser |
| Hardening i DB-së: search_path, revoke nga anon/public | `supabase/migrations/20261210065705_phase_a_security_hardening.sql` (aplikuar në DEV) | Advisor-i: 3 gjetje → 0 për anon dhe search_path; mbetet D-008 (e qëllimshme) dhe fjalëkalimet e rrjedhura (cilësim në Dashboard) |
| Testet RLS me identitetet reale të DEV-it (owner, HR, user, anon), pa lënë të dhëna | `supabase/tests/phase_a_rls.sql` | 12/12 ✔. Pas testit nuk mbeti asnjë rekord `[TEST]`. Roli i Tigranit mbeti `user` |
| `npm test` me teste për rregullat ekzistuese (progresi mujor, zbritjet disiplinore, bilanci i pushimeve) | `package.json`, `tests/shared-utils.test.mjs` | 5/5 ✔ |
| Gjeneratori i tipave lejon DEV-in (allowlist) | `scripts/generate-database-types.mjs` | — |

## Faza B2: klasifikimi i projekteve
- Migrimi `20261210074456_b2_project_classification.sql`: `projects.project_type` (7 lloje) dhe `type_confirmed`; projektet ekzistuese marrin "Operacione të brendshme" të pakonfirmuar. Tabela `objective_project_links`. Lloji ndryshohet vetëm nga RPC me audit (trigger e ndalon ndryshimin direkt).
- UI: karta "Klasifikimi dhe objektivat" te faqja e projektit.
- Verifikimi: `supabase/tests/b2_classification.sql` 12/12 ✔, përfshirë që krijimi dhe editimi ekzistues i projekteve vazhdojnë të punojnë.

## Faza B3: cikli i jetës
- Migrimi `20261210074900_b3_lifecycle.sql`: shabllonet (produkti 12 faza, klienti 15 hapa), `project_phases`, `project_phase_deliverables`, `project_phase_finance` (vetëm Drejtori), `project_decisions`.
- Rregullat: fazat mund të mbivendosen; faza përfundon vetëm kur të gjitha dorëzimet kanë evidencë; pauza, anashkalimi dhe rihapja kërkojnë arsye; vendimi "Pauzo"/"Ndërprit" pauzon fazat në proces; shumat e panjohura mbeten null.
- Lejet: Drejtori menaxhon; përgjegjësi i fazës shënon dorëzimet; anëtarët e projektit dhe HR lexojnë, pa shumat.
- UI: karta "Cikli i jetës" te faqja e projektit.
- Verifikimi: `supabase/tests/b3_lifecycle.sql` 24/24 ✔; në browser si Drejtor: lloji → 12 faza → nisja e fazës 1 → dorëzim me evidencë. Të dhënat e testit u fshinë.
- **Ende jo:** editor për shabllonet (shabllone ka vetëm për SaaS dhe projekt klienti; llojet tjera i shtojnë fazat me dorë); metrikat financiare sipas llojit dhe kosto/faturim (Faza E); aprovime shumë-nivelëshe; pamja si punonjës nuk është provuar në browser.

## Faza C1: roadmap
- Migrimi `20261210075811_c1_roadmap.sql`: `milestones`, `milestone_dependencies` (pa cikle), `roadmap_baselines` (snapshot i pandryshueshëm, i versionuar).
- Rregullat: plani aprovohet vetëm kur çdo milestone ka datë; pas aprovimit, ndryshimi i datës ose varësive dhe shtimi kërkojnë arsye; milestone përfundon vetëm me evidencë dhe pasi të jenë kryer varësitë.
- Vonesat (`shared/utils/roadmap.ts`): shfaqet vetëm kufiri i poshtëm "jo më herët se" nga varësitë dhe afatet e kaluara. Nuk është parashikim.
- UI: karta "Roadmap" te projekti (timeline, devijimi nga plani i aprovuar, versionet) dhe faqja `/roadmap` për të gjitha projektet, sipas muajit/tremujorit.
- Verifikimi: `supabase/tests/c1_roadmap.sql` 20/20 ✔; teste të kodit 26/26 ✔; në browser si Drejtor: 2 milestones me varësi → paralajmërim vonese → aprovim → `/roadmap`. Të dhënat e testit u fshinë.
- **Ende jo:** varësi mes projekteve; ndikimi në kosto. Rruga kritike dhe parashikimi u shtuan më pas (C3, më poshtë); Kanban-i u shtua në C2.

## Faza C2: detyrat (work items)
- Migrimi `20261210080539_c2_work_items.sql`: `work_items` (epic → feature → detyrë → nëndetyrë), `work_item_dependencies`, `work_item_criteria`, `work_item_comments`, `work_workflows`, `work_categories` (14).
- Workflow: inxhinierik (Backlog → Gati → Në punë → Code review → QA → Aprovim → Gati për publikim → E publikuar → E përfunduar) dhe standard (Backlog → Gati → Në punë → Shqyrtim → E përfunduar). Konfigurohen në DB.
- Rregullat: vetëm hapi i radhës përpara; kthimi mbrapa kërkon arsye; detyra nuk përfundon me kritere të detyrueshme, varësi ose nënpunë të hapura, ose pa evidencë; përgjegjësi nuk aprovon punën e vet kur ka shqyrtues; detyra e bllokuar nuk ecën përpara.
- Lejet: Drejtori krijon dhe anulon; përgjegjësi dhe shqyrtuesi lëvizin dhe raportojnë; anëtarët e projektit lexojnë dhe komentojnë. Njoftime brenda aplikacionit.
- UI: Kanban me kërkim dhe filtër te projekti, dritarja e detyrës (kritere, orë, bllokim, GitHub, komente, histori), faqja `/my-work`.
- Verifikimi: `supabase/tests/c2_work_items.sql` 25/25 ✔; teste të kodit 33/33 ✔; në browser si Drejtor: krijim → kriter → lëvizje → `/my-work` → hapja e detyrës. Të dhënat e testit u fshinë.
- **Ende jo:** shabllonet, detyrat pa projekt, editor për workflow, kosto për detyrë (Faza E). Bashkëngjitjet, përsëritja dhe caktimi në grup u shtuan më pas (C3, më poshtë); drag-and-drop ekziston te Kanban-i.

## Faza D1: kapaciteti
- Migrimi `20261210081445_d1_capacity.sql`: `work_schedules`, `skills`, `profile_skills`, `allocations`. Ripërdoren `departments`, pushimet e aprovuara dhe festat zyrtare.
- Llogaritja (`shared/utils/capacity.ts`): kapaciteti javor = orari − festat − pushimet; puna e planifikuar = orët e mbetura (ose të vlerësuara) të detyrave të hapura, të shpërndara deri te afati. Pa orar = "i panjohur" (nuk supozohet 40h); detyrat pa orë numërohen, nuk hamendësohen.
- Rreziqet: mbingarkesë, detyra pa përgjegjës, afate gjatë pushimit, projekt që varet nga një person.
- Lejet: Drejtori dhe HR shohin kapacitetin dhe menaxhojnë orarin, aftësitë, departamentet; alokimet vetëm Drejtori. Nga pushimet merren vetëm datat.
- UI: faqja `/capacity` (6 javë) dhe dritarja për çdo punonjës.
- Verifikimi: `supabase/tests/d1_capacity.sql` 17/17 ✔; teste të kodit 43/43 ✔; në browser si Drejtor: orar 40h → alokim 50% → tabela. Të dhënat e testit u fshinë.
- Gjatë provës u rregullua: format te dritarja e punonjësit dhe e detyrës riktheheshin pas çdo ruajtjeje.
- **Ende jo:** ekipet (veç departamenteve), boshllëqet e aftësive (detyrat s'kanë ende aftësi të kërkuara), kostot konfidenciale të punësimit (Faza E), pamja e kapacitetit për vetë punonjësin.

## Faza D2: hapësira ime
- Pa migrim. Faqja `/my-work` ("Hapësira ime"): sot / këtë javë / më vonë, shqyrtimet dhe bllokimet, orët e javës, hyrja/dalja, milestones në 30 ditë, objektivat e mia, projektet, njoftimet.
- Raporti ditor përgatitet nga detyrat e ndryshuara sot (punët, të përfunduarat, problemet, plani i nesërm) dhe hapet te `/reports` për kontroll. Orët i shton punonjësi; asgjë nuk dërgohet automatikisht.
- Verifikimi: teste të kodit 47/47 ✔; në browser si Drejtor: dy detyra testi → Hapësira ime → raporti u plotësua (nuk u dërgua). Të dhënat u fshinë.
- **Ende jo:** takimet (nuk ka burim kalendari; vjen me integrimet, Faza H), raporti javor, prova në browser si punonjës.

### Faza H — Integrimet, përmbledhja ditore dhe asistenti AI
- **GitHub:** webhook `/api/integrations/github/webhook` me nënshkrim HMAC. `AT-<numri>` në commit, pull request ose emër dege e lidh me detyrën. Nuk ndryshon statusin. Dërgesa e përsëritur injorohet.
- **Konfigurimi (ende i pabërë):** `GITHUB_WEBHOOK_SECRET` në server + webhook në GitHub me content type `application/json`, ngjarjet Pushes dhe Pull requests.
- **Kalendari:** `/api/calendar/my.ics` — eksport njëherësh i afateve të mia dhe milestone-ve që kam të drejtë t'i shoh. Nuk është sinkronizim i drejtpërdrejtë.
- **`/assistant` (vetëm Drejtori):** përmbledhja e ditës nga të dhënat e panelit, pa AI; gjendja reale e lidhjeve.
- Verifikimi: `supabase/tests/h_integrations.sql` 10/10 ✔; teste të kodit 89/89 ✔; typecheck dhe build ✔; webhook me HTTP: nënshkrim i gabuar → 401, i saktë → 200, përsëritja → duplicate; në browser si Drejtor. Të dhënat e provës u fshinë. Dërgesë reale nga GitHub nuk është provuar.
- **Asistenti AI** (`/assistant`, vetëm Drejtori): modeli `claude-opus-5-5` merr pyetjen dhe një përmbledhje të panelit me fusha të zgjedhura një nga një (`shared/utils/assistant.ts`). Nuk ka mjete as qasje në DB. Përgjigjja citon pjesën nga vjen dhe tregon kohën e të dhënave; mund të ruhet si propozim vendimi që pret aprovim. Çdo pyetje regjistrohet te `ai_requests`; kufiri 20 në orë.
- **Konfigurimi:** `OPENROUTER_API_KEY` (përdoret në DEV, modeli `anthropic/claude-opus-5.5`) ose `ANTHROPIC_API_KEY`. Pa asnjërin, faqja thotë "Jo i lidhur" dhe API kthen 503. Lidhja me OpenRouter u provua me një mesazh real pa të dhëna të kompanisë.
- Verifikimi i AI-së: `supabase/tests/h_ai_requests.sql` 6/6 ✔; teste të kodit 92/92 ✔ (përfshirë SDK-në kundrejt një zëvendësuesi lokal); typecheck dhe build ✔; rrjedha pyetje → përgjigje → regjistrim u provua në browser me zëvendësuesin lokal. **Me Claude-in e vërtetë nuk është provuar** (mungon çelësi), as butoni "Ruaje si propozim vendimi".
- **Ende jo:** bisedë me pyetje vijuese, sinkronizim kalendari dhe lidhje të tjera.

### Testimi sipas roleve në browser (10 dhj 2026)
- **Punonjës (Tigran):** faqet dhe API-të e Drejtorit bllokohen; Hapësira ime dhe lëvizja e detyrës së vet punojnë; veprimet mbi punën e të tjerëve refuzohen (403).
- **HR (Naim):** Kapaciteti, Shitjet (vetëm kontaktet e veta) dhe Rreziqet hapen; Paneli, Financat dhe Asistenti bllokohen; aprovimi i vendimit, mbyllja e rrezikut dhe krijimi i detyrës refuzohen.
- **U rregullua:** HR me kontakte të caktuara nuk e shihte lidhjen "Shitjet" në menu (`AppSidebar.vue`).

### C3 — Bashkëngjitjet, detyrat e përsëritura, caktimi në grup (10 dhj 2026)
- **Bashkëngjitjet:** deri në 4 MB (kufiri i serverless), 20 për detyrë; PDF, foto, Word, Excel, PowerPoint, TXT, CSV, ZIP. Bucket privat `work-attachments`; shkarkimi me lidhje 1-minutëshe. Ngarkon çdo anëtar i projektit; fshin ai që ngarkoi ose Drejtori.
- **Përsëritja** (çdo ditë, javë, muaj): e cakton Drejtori; kërkon afat. Kur detyra bëhet Done krijohet e radhës me kriteret të paplotësuara. Nuk ka planifikues: nëse detyra nuk përfundohet, e reja nuk krijohet.
- **Caktimi në grup:** Drejtori zgjedh deri në 100 detyra të hapura të një projekti; ose ndryshohen të gjitha ose asnjë.
- Verifikimi: `supabase/tests/c3_task_extras.sql` 17/17 ✔; teste të kodit 95/95 ✔; typecheck dhe build ✔; në browser si Drejtor: ngarkim, shkarkim, fshirje, përsëritje, caktim në grup. Të dhënat e provës u fshinë. Si punonjës në browser nuk u provua.
- **Kufizim:** kur fshihet një detyrë ose projekt, skedarët në storage mbeten (të paarritshëm).

### B4 — Kontratat e projekteve të klientëve (10 dhj 2026)
- Te projekti i llojit "softuer për klient" ose "mirëmbajtje": kontrata (klienti, vlera, monedha, fushëveprimi, orët dhe kostoja e vlerësuar, garancia, mirëmbajtja) dhe kërkesat për ndryshim me aprovimin e klientit (kush dhe kur). **Vetëm Drejtori.**
- Kontraktuar = vlera + ndryshimet e aprovuara. Faturuar, arkëtuar, e fituar dhe kostot vijnë nga regjistri i financave (`shared/utils/contract.ts`); faturat nuk dublohen. Pa kurs këmbimi, shifra shfaqet si e panjohur.
- Verifikimi: `supabase/tests/b4_client_contracts.sql` 17/17 ✔; teste të kodit 99/99 ✔; typecheck dhe build ✔; në browser si Drejtor. Në DEV mbeti si shembull kontrata "Alpina AG" me dy kërkesa për ndryshim. Si HR/punonjës u provua vetëm në DB.
- **Ende jo:** dokumenti i kontratës si bashkëngjitje, historiku i versioneve të kontratës në UI, kujtesë para skadimit të garancisë. Projekti me kontratë nuk mund të fshihet.

### C3 — Rruga kritike dhe parashikimi (10 dhj 2026)
- Te roadmap-i i projektit (`shared/utils/forecast.ts`, pa ndryshime në DB): rruga kritike, data më e hershme e përfundimit me vonesat e sotme, dhe "po sikur" (vonesë e një milestone-i, pa ruajtur asgjë).
- Supozimi: çdo hap kërkon aq kohë sa i jep plani pas varësisë së fundit. Vonesa tipike shfaqet vetëm me ≥3 milestone të përfunduar; ritmi i detyrave me ≥5 detyra në 8 javë.
- Verifikimi: teste të kodit 107/107 ✔; typecheck ✔; në browser si Drejtor.
- **Ende jo:** parashikim sipas kapacitetit të ekipit, ndikimi i vonesës në kosto, varësi mes projekteve, shtyrja e datave me drag-and-drop.

### G2 — Raporti javor dhe mujor (10 dhj 2026)
- Te `/assistant` (vetëm Drejtori): skedat Ditore / Javore / Mujore, tekst që kopjohet, pa AI (`shared/utils/reports.ts`, `/api/management/report`).
- Javor: detyrat dhe milestone-t e përfunduara në 7 ditë, vonesat, bllokimet, afatet e 7 ditëve të ardhshme, rreziqet e reja, vendimet. Mujor (12 muajt e fundit): të ardhurat, kostot, fitimi, rrjedha e parasë krahasuar me muajin para, kostot më të mëdha, sipas projekteve, faturat e papaguara.
- Verifikimi: teste të kodit 111/111 ✔; typecheck dhe build ✔; në browser si Drejtor.
- **Ende jo:** dërgimi automatik me email, eksport PDF/Excel.

### C4 — Kërkimi global dhe shabllonet e detyrave (11 dhj 2026)
- **Kërkimi** (butoni "Kërko" ose Ctrl+K): projekte, detyra (edhe me numër), milestone, objektiva, rreziqe, kontakte. Kërkon me sesionin e përdoruesit, pra RLS vendos çka gjendet.
- **Shabllonet:** Drejtori ruan një detyrë si shabllon (përshkrimi, prioriteti, orët, kriteret) dhe krijon prej tij detyrë të re në Backlog.
- Verifikimi: `supabase/tests/c4_task_templates.sql` 10/10 ✔; teste të kodit 113/113 ✔; typecheck dhe build ✔; në browser si Drejtor. Kërkimi si HR/punonjës nuk u provua në browser.
- **Ende jo:** editim i shabllonit, kërkim te dokumentet dhe stafi.

### Plotësimet e 11 dhj 2026 (pa integrimet)
- **Metrika:** marzhi i kontributit, ROI (Financat); kthimi i CAC, humbja e të ardhurave, NRR (Shitjet). Formula shfaqet me secilën.
- **Strategjia:** fusha "Varet nga" për objektivin (vetëm Drejtori).
- **Rreziqet:** rreziku me datë rishikimi të kaluar del te prioritetet e Drejtorit.
- **Projektet:** shabllone fazash për të 7 llojet. Buxheti dhe kostoja për fazë ekzistonin tashmë.
- **Shitjet:** onboarding, kërkesa mbështetjeje dhe feedback për klient (vetëm Drejtori).
- **Kapaciteti:** aftësitë që kërkon projekti dhe cilat mungojnë; kostoja mujore e punonjësit (konfidenciale, vetëm Drejtori; auditi nuk e ruan shumën) dhe kostoja e ekipit sipas projekteve.
- **AI:** pyetje vijuese (3 të fundit) dhe propozime për ndarjen e detyrave. Tani dërgohen edhe ngarkesa, aftësitë dhe detyrat pa përgjegjës; kostot jo.
- Verifikimi: teste të kodit 121/121 ✔; `f2_customer_care.sql` 11/11 ✔; `d2_costs_skills.sql` 10/10 ✔; typecheck dhe build ✔; në browser si Drejtor: aftësitë dhe kostot, metrikat, onboarding-u, varësitë, AI me pyetje vijuese. Të dhënat e provës u fshinë.
- **Ende jo:** ekipet si njësi veç departamenteve, vlerësimi i performancës, pagesat e pjesshme, parashikimi sipas kapacitetit, varësitë mes projekteve, detyrat pa projekt, takimet.

### Testimi sipas roleve i funksioneve të reja (11 dhj 2026, në browser)
- **HR (Naim):** kostot dhe kontratat nuk shihen; caktimi në grup, shabllonet, përsëritja, varësitë, klientët, raportet dhe AI → 403; Kapaciteti dhe parashikimi shihen; kërkimi kthen vetëm kontaktet e veta.
- **Punonjës (Tigran):** Kapaciteti, Financat, raportet, AI dhe veprimet e Drejtorit → 403; kontrata nuk shihet; ngarkim, shkarkim dhe fshirje e skedarit të vet punojnë; HTML refuzohet; kërkimi nuk kthen kontakte apo rreziqe të të tjerëve.
- Asnjë gabim nuk u gjet.

### Integrimet u hoqën (11 dhj 2026)
Me kërkesë të përdoruesit: lidhja me GitHub (webhook, lidhjet te detyra, fusha e URL-së) dhe eksporti i kalendarit `.ics` u hoqën nga kodi; tabelat `work_item_links` dhe `integration_deliveries` (bosh) u fshinë në DEV. Teams, SharePoint, Jira, pagesat dhe analitika nuk do të bëhen. Pjesët e Fazës H më sipër që përshkruajnë GitHub-in dhe kalendarin janë historike. Dokumentet ngarkohen te materialet e projektit dhe te detyrat.

### C5 — HR cakton detyra (11 dhj 2026)
- HR (manager) krijon, edito dhe cakton detyra, edhe në grup. Anulimi, kriteret e pranimit, përsëritja dhe shabllonet mbeten vetëm te Drejtori.
- Verifikimi: `supabase/tests/c5_hr_assigns.sql` 9/9 ✔; teste të kodit, typecheck dhe build ✔; në browser si HR: krijim dhe caktim detyre ✔.

### Orët e javës (11 dhj 2026)
Detyrat në In Review nuk numërohen më te ngarkesa e përgjegjësit (Hapësira ime, Kapaciteti, Paneli). Kartela "Orët këtë javë" tregon sa detyra nuk janë llogaritur (pa orë ose pa afat). Teste 117/117 ✔; në browser ✔.

### Faza H — Integrimet dhe përmbledhja ditore (pjesërisht)
- **GitHub:** webhook `/api/integrations/github/webhook` me nënshkrim HMAC. `AT-<numri>` në commit, pull request ose emër dege e lidh me detyrën. Nuk ndryshon statusin. Dërgesa e përsëritur injorohet.
- **Konfigurimi (ende i pabërë):** `GITHUB_WEBHOOK_SECRET` në server + webhook në GitHub me content type `application/json`, ngjarjet Pushes dhe Pull requests.
- **Kalendari:** `/api/calendar/my.ics` — eksport njëherësh i afateve të mia dhe milestone-ve që kam të drejtë t'i shoh. Nuk është sinkronizim i drejtpërdrejtë.
- **`/assistant` (vetëm Drejtori):** përmbledhja e ditës nga të dhënat e panelit, pa AI; gjendja reale e lidhjeve.
- Verifikimi: `supabase/tests/h_integrations.sql` 10/10 ✔; teste të kodit 89/89 ✔; typecheck dhe build ✔; webhook me HTTP: nënshkrim i gabuar → 401, i saktë → 200, përsëritja → duplicate; në browser si Drejtor. Të dhënat e provës u fshinë. Dërgesë reale nga GitHub nuk është provuar.
- **Ende jo:** asistenti AI (pyetje-përgjigje me burime dhe propozime që kërkojnë aprovim). Kërkon paketën `@anthropic-ai/sdk`, një çelës API dhe pëlqimin që përmbledhje të të dhënave të kompanisë t'i dërgohen Anthropic. Po ashtu: sinkronizim kalendari dhe lidhje të tjera.

### B1 — Objektivat dhe rezultatet kyçe (OKR)
- Migrimi `20261210071131_b1_strategy_okr.sql`: `company_profile` (vizioni, misioni, monedha e raportimit), `strategy_periods`, `objectives`, `key_results`, `key_result_measurements`, `objective_project_links`, `business_events` (auditi, vetëm shtim). Migrimi `b5` shton varësitë mes objektivave.
- Progresi llogaritet vetëm nga matjet e verifikuara (D-005), jo nga detyrat e kryera. Vlera e panjohur është `null`, jo 0. Matjet dorëzohen nga përgjegjësi dhe verifikohen; objektivat aprovohen nga Drejtori.
- UI: `/strategy`. Drejtori sheh objektivat, vizionin dhe misionin, kërkesat që presin aprovim; punonjësi sheh vetëm rezultatet e veta (`MyResults`).
- Verifikimi: `supabase/tests/b1_okr.sql` 33/33 ✔.

### E1/E2 — Financat dhe simulimet (vetëm Drejtori)
- Migrimet `e1_finance`, `e2_scenarios`, `e3_partial_payments`: transaksione me faza (planifikuar, angazhuar, akruar, faturuar, paguar, anuluar), ndarje e kostove të përbashkëta, kurse historike EUR/CHF/USD, buxhete, gjendja e llogarisë, skenarë. Shumat në cent, me të njëjtin rrumbullakim në DB dhe në kod (D-007).
- Treguesit (të ardhura, marzhe, fitim, ROI, rrjedha e parasë, MRR, ARR, burn, runway) kanë formulë të shkruar; kur mungon kursi ose të dhënat, vlera është "e panjohur", jo 0.
- Simulimi: 12/24/36/60 muaj, tre skenarë, analizë ndjeshmërie, planifikim i kundërt. Faqet `/finance`, `/finance/simulation`.
- Verifikimi: `e1_finance.sql` 26/26, `e2_scenarios.sql` 11/11, `e3_partial_payments.sql` 13/13 ✔.

### F — Rritja komerciale
- Migrimet `f_commercial` dhe `f2_customer_care`: kontakte (leads) me pipeline, klientë, abonime, plane, tregje, fushata, kujdesi ndaj klientit. Treguesit: CAC, LTV, LTV/CAC, kthimi i CAC, churn, NRR, MRR.
- Faqja `/commercial`. Verifikimi: `f_commercial.sql` 18/18, `f2_customer_care.sql` 11/11 ✔.

### G — Rreziqet, vendimet dhe paneli i Drejtorit
- Migrimi `g_risks_decisions`: regjistri i rreziqeve (gjasa × ndikimi, masa, përgjegjës, rishikim), vendimet e menaxhimit me alternativa dhe ndikim financiar. Faqja `/risks`; paneli `/management` (pyet "ku jemi sot?").
- Verifikimi: `g_governance.sql` 17/17 ✔.

### H — AI përmes OpenRouter (faqja AXI)
- Pa integrime të jashtme (D-012). Mbetet vetëm AI: `/assistant`, e quajtur **AXI (AtomX Intelligence)** në meny. Vetëm Drejtori. Modeli merret nga `OPENROUTER_MODEL`; çelësi nga `OPENROUTER_API_KEY`.
- AI merr një përmbledhje të zgjedhur fushë për fushë (D-011): financat dhe shitjet në total, projektet, objektivat, prioritetet, ekipin (pa paga), faturat e hapura (pala, shuma, afati; pa përshkrimet) dhe regjistrin e rreziqeve. Nuk ka mjete shkrimi. Çdo pyetje regjistrohet te `ai_requests`.
- **Analizo rreziqet:** AI sugjeron deri në 5 rreziqe nga të dhënat, secili me arsye. Asgjë nuk ruhet vetë: Drejtori i shqyrton dhe i shton me dorë (D-015).
- Verifikimi: `h_ai_requests.sql` 6/6, teste të kodit për formën e kërkesës, faturat, regjistrin dhe leximin e propozimeve ✔. Në browser si Drejtor: pyetja për faturat u përgjigj saktë; analiza dha 3 rreziqe me arsye.

### Pagesat e pjesshme, takimet, ekipet (11 dhj 2026)
- Shih seksionin më poshtë. Vlerësimet e performancës u ndërtuan dhe u hoqën më të njëjtën ditë me kërkesën e përdoruesit (D-013); tabela u fshi nga DEV me `i3_remove_performance_reviews`.

### Si ekzekutohen kontrollet
```
npm test
npm run typecheck
npm run build
```
Testi RLS: ekzekuto `supabase/tests/phase_a_rls.sql` në SQL editor-in e DEV-it. Çdo rresht duhet të ketë `pass = true`.

## Ndryshimet në DB (DEV)
Të gjitha janë shtuese dhe të prapambështetshme; asnjë nuk është ekzekutuar në prodhim. Skedarët janë te `supabase/migrations`.
| Versioni | Emri | Lloji |
|---|---|---|
| 20261210065705 | phase_a_security_hardening | Vetëm privilegje dhe search_path; pa ndryshim të dhënash |
| 20261210071131 | b1_strategy_okr | Tabela dhe RPC të reja, aditive |
| 20261210074456 | b2_project_classification | 2 kolona të reja te projektet |
| 20261210074900 | b3_lifecycle | Shabllone, faza, dorëzime, financa e fazës |
| 20261210075811 | c1_roadmap | Milestone, varësi, baseline |
| 20261210080539 | c2_work_items | Detyrat, kriteret, komentet, kategoritë |
| 20261210081445 | d1_capacity | Departamente, aftësi, orare, alokime |
| 20261210082814 | e1_finance | Financat (vetëm Drejtori) |
| 20261210083748 | e2_scenarios | Skenarët e simulimit |
| 20261210090143 | c2_four_status_workflow | 4 statuse (D-010) |
| 20261210122459 | f_commercial | CRM dhe abonime |
| 20261210123541 | g_risks_decisions | Rreziqet dhe vendimet |
| 20261210124701 | h_github_links | U hoq më vonë (D-012) |
| 20261210125429 | h_ai_requests | Regjistri i pyetjeve te AI |
| 20261210133743 | c3_task_attachments_repeat_bulk | Bashkëngjitje, përsëritje, caktim në grup |
| 20261210140322 | b4_client_contracts | Kontrata dhe ndryshime kontrate |
| 20261211073006 | c4_task_templates | Shabllone detyrash |
| 20261211081630 | b5_objective_dependencies | Varësi mes objektivave |
| 20261211081754 | b6_lifecycle_templates_all_types | Shabllone për të gjitha llojet |
| 20261211081826 | f2_customer_care | Kujdesi ndaj klientit |
| 20261211082009 | d2_employee_costs_skill_needs | Kostot e punonjësve dhe nevojat për aftësi |
| 20261211085602 | h_remove_github_integration | Heq tabelat bosh të integrimit |
| 20261211090233 | c5_hr_assigns_tasks | HR cakton detyra |
| 20261211120751 | b7_insert_phase_at_position | Fazë e re në çdo vend |
| 20261211122257 | e3_partial_payments | Pagesat e pjesshme dhe mbrojtja e faturës |
| 20261211122504 | i1_meetings | Takimet |
| 20261211122629 | i2_teams_and_reviews | Ekipet (vlerësimet u hoqën më pas) |
| 20261211125057 | i3_remove_performance_reviews | Heq vlerësimet |
| 20261215120432 | j1_invoices | Faturat, numërimi, të dhënat e kompanisë |
| 20261215121104 | j2_invoice_design_fields | Fusha për dizajnin e faturës |

## Kufizime dhe rreziqe të njohura
- **Çelësi live i Brevo në `.env` lokal (DEV).** Pushimet, rastet HR dhe ftesat në DEV dërgojnë email të vërtetë te Lumbardh, Naim dhe Tigran. Vendim i nevojshëm: çelës i veçantë për DEV ose çaktivizim i email-it në DEV.
- Mbrojtja nga fjalëkalimet e rrjedhura është e çaktivizuar: Supabase Dashboard → Auth → Password security.
- `xlsx` 0.18.5 ka cenueshmëri të njohura. Zëvendësimi do të bëhet si hap i veçantë.
- Në DEV mungojnë të dhënat bazë: asnjë departament, pozitë apo kontratë, dhe vetëm një projekt `TEST`. Për testim me të dhëna reale, Faza B kërkon objektivat dhe KR-të reale nga Drejtori.
- Rolet në DEV: Lumbardh = owner, Naim = manager (HR), Tigran = user. Drafti i mëparshëm përmendte një mospërputhje. Rolet nuk janë ndryshuar.

## Çka mbetet nga kërkesat e Drejtorit
- **Roadmap:** pamja Gantt, zhvendosja e datave me maus, parashikimi sipas kapacitetit të ekipit, kostoja e vonesës, varësitë mes projekteve.
- **Detyrat:** kostoja e detyrës, lidhja e drejtpërdrejtë me objektivin, detyra pa projekt.
- **Rolet:** vetëm Drejtor, HR dhe punonjës; nuk ka role për menaxher departamenti, financa, marketing.
- **Punonjësi:** raport javor, dokumentet te "Hapësira ime".
- **Menaxhimi:** parashikime te paneli, përshkallëzimi i rreziqeve, rregulla sipas llojit të projektit.
- **Testim:** teste nga fillimi në fund në browser, teste shpejtësie, backup para migrimeve në prodhim.
- **Hequr me vendim:** integrimet e jashtme, vlerësimi i performancës, 9 hapat e detyrave.

## Partial payments, meetings, teams, performance reviews (2026-12-11, DEV only)

- Partial payments of an invoice (`finance_payments`); the invoice becomes paid
  when they reach its amount; cash flow counts each payment on its own date.
  Migration `20261211122257_e3_partial_payments`.
- Meetings in "Hapësira ime", created by Director/HR, in-app notifications only.
  Migration `20261211122504_i1_meetings`.
- Teams (Capacity page) and performance reviews (`/reviews`): written by a
  person, task facts shown as help only, no automatic score; draft is private
  until sent; the employee reads and replies.
  Migration `20261211122629_i2_teams_and_reviews`.
- Checks: SQL e3 13/13, i1 10/10, i2 16/16 (the last two were re-run alone after
  a wrong table name in the test); npm test 121/121; typecheck and build pass;
  browser checked as Director and employee (meeting visible, review read and
  answered, 403 on finance, capacity and all create actions), and as HR (manages
  teams and meetings, reviews employees only, no finance).
- Later the same day performance reviews were removed from the application at the
  user's request (page, menu, API). Teams stay.
  The table and its functions were dropped from DEV (the only row was an
  example), migration `20261211125057_i3_remove_performance_reviews`.

## Invoices (2026-12-15, DEV only)

- Page `/finance/invoices` (Director only): drafts, issue, cancel, PDF in Albanian,
  English or German, laid out like the company's own invoice (logo, invoice box,
  parties, services table, green total bar, bank details, signatures).
- Issuing gives the next number of the year (AX-2026-001), stores the company
  details as they were, and adds the invoice to the finance ledger as "invoiced"
  revenue, so part payments work on it right away.
- Migrations `20261215120432_j1_invoices` and `20261215121104_j2_invoice_design_fields`.
- Checks: SQL j1 22/22 and j2 8/8 (rolled back), npm test 129/129, typecheck.
- Known limits: the ledger entry holds the total including VAT, so revenue figures
  include VAT when an invoice has VAT. The company's legal details (address, IBAN)
  still have to be entered under "Të dhënat e kompanisë" before the first invoice
  can be issued. PDF checked by eye for the Albanian and German samples only.
