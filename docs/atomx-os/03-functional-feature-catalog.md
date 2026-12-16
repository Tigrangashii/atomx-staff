# Katalogu funksional F01–F14

Intervalet janë javë-person orientuese për zhvillim, QA dhe dokumentim, jo afate; përjashtojnë pritjen e miratimit dhe kredencialeve. Saktësohen pas scope/UI approval. Lejet specifike plotësohen nga matrica 07.

## F01 — Strategji & OKR

- **Gjendja dhe ripërdorimi:** Mungon; ripërdor profiles/departments/projects.
- **Qëllimi, rrjedha dhe UI:** Drejtori planifikon e miraton; menaxheri dorëzon evidencë; punëtori sheh të caktuarat. Workspace me planet, KR dhe aprovimet.
- **DB, backend dhe kufiri:** strategy_versions, objectives, key_results, observations; API revision/audit dhe kalkulim i verifikuar; pa task proxy
- **Varësitë:** A.
- **Pranimi:** Objektiv vjetor→mujor/individual, vlera bazë/synim/aktuale, varësi, mospërputhje dhe miratim të testuara.
- **Vlerësimi:** 4–7 javë-person.

## F02 — Produkte & projekte

- **Gjendja dhe ripërdorimi:** Përmirësim i projects dhe assignments.
- **Qëllimi, rrjedha dhe UI:** Drejtori klasifikon, menaxheri plotëson kontekstin, punëtori sheh projektin e caktuar. Zgjero listën/detajin ekzistues.
- **DB, backend dhe kufiri:** Shtatë lloje: SaaS, R&D, projekt klienti, mirëmbajtje, partneritet, operacione, kampanjë; shabllone dhe kritere të versionuara me FK te projects; jo klon
- **Varësitë:** A; F01 për lidhje strategjike.
- **Pranimi:** Projektet historike mbeten të përdorshme dhe shtatë klasat verifikohen.
- **Vlerësimi:** 3–5 javë-person.

## F03 — Lifecycle

- **Gjendja dhe ripërdorimi:** Mungon; projekti ekzistues është prind.
- **Qëllimi, rrjedha dhe UI:** Drejtori zgjedh shabllon dhe vendos vazhdo/pauzo/pivot/mbyll; menaxheri dorëzon; ekipi plotëson deliverables. Tab lifecycle.
- **DB, backend dhe kufiri:** Phase instances, deliverables, gates dhe evidence; lifecycle produkti nga kërkimi në scaling, klienti nga lead në support. Ndaj kontraktim/faturim/njohje/arkëtim; jo kontabilitet dublikatë.
- **Varësitë:** F02; F08 për actuals.
- **Pranimi:** Faza të mbivendosura, hyrje/dalje, aprovime, plan/actual, kosto, change requests dhe handover të testuara.
- **Vlerësimi:** 5–9 javë-person.

## F04 — Roadmap & milestones

- **Gjendja dhe ripërdorimi:** Partial: progresi mujor nuk është roadmap.
- **Qëllimi, rrjedha dhe UI:** Planifikim dhe aprovim nga drejtuesit, lexim i autorizuar për ekipin; flash timeline/Gantt/Kanban dhe listë për mobile.
- **DB, backend dhe kufiri:** Roadmap versions, baselines, milestones, dependencies; cycle checks, critical path dhe forecast me pasiguri; alokime nga burimet, jo kopje
- **Varësitë:** F03; F05/F06/F08 për forecast.
- **Pranimi:** Vonesa propagandohet me shpjegim; baseline ruhet dhe ndryshimi auditohet; pa datë të sajuar.
- **Vlerësimi:** 6–10 javë-person.

## F05 — Task management

- **Gjendja dhe ripërdorimi:** Mungon në HEAD; raportet ditore nuk janë detyra.
- **Qëllimi, rrjedha dhe UI:** Menaxheri cakton; punëtori dorëzon; reviewer verifikon, kthen ose rihap. Work tab dhe inbox.
- **DB, backend dhe kufiri:** Work items, edges, checklist, attachments/comments, estimates/actual/remaining, reviewer, blockers, templates/recurrence, GitHub refs; API transitions CAS; jo task duplicat i jashtëm
- **Varësitë:** F02/F03/F04 bazë.
- **Pranimi:** Epic→feature→task/subtask me kritere të detyrueshme, workflow konfigurueshëm, bulk, recurrence dhe audit.
- **Vlerësimi:** 6–10 javë-person.

## F06 — Kapacitet & burime

- **Gjendja dhe ripërdorimi:** Partial: profile, departments, assignments, leave/attendance.
- **Qëllimi, rrjedha dhe UI:** Menaxheri planifikon ekipin; punëtori sheh orarin personal; Drejtori shqyrton konfliktet. Tabs staf/projekt.
- **DB, backend dhe kufiri:** Teams, skills, schedules, allocations, confidential cost rates; kalkulim pa mbivendosje pushimesh; pa performancë automatike nga orët
- **Varësitë:** F02/F05.
- **Pranimi:** Konfliktet, boshllëqet e aftësive dhe mungesa e owner-it dalin me burim; pagat të izoluara.
- **Vlerësimi:** 4–8 javë-person.

## F07 — Hapësira ime

- **Gjendja dhe ripërdorimi:** Partial: dashboard, raport dhe njoftime.
- **Qëllimi, rrjedha dhe UI:** Punëtori sheh prioritete sot/javë, projekte, blloqe, dokumente, reviews, takime/orë; menaxheri sheh inbox të autorizuar.
- **DB, backend dhe kufiri:** Read models nga task/HR/kalendari; mos dubliko regjistrime GitHub ose orësh
- **Varësitë:** F05/F06; F14 për calendar sync.
- **Pranimi:** Rrjedhë personale responsive dhe update pa hyrje të dyfishta.
- **Vlerësimi:** 3–5 javë-person.

## F08 — Financë menaxheriale

- **Gjendja dhe ripërdorimi:** Mungon; jo zëvendësim i kontabilitetit ligjor.
- **Qëllimi, rrjedha dhe UI:** Staf i autorizuar regjistron kosto, faturë dhe pagesë; Drejtori sheh variancë/profit dhe drill-down privat.
- **DB, backend dhe kufiri:** Ledger menaxherial, budgets, allocations, invoices/payments, FX EUR/CHF/USD; planned/committed/accrued/invoiced/paid të dalluara; formula dhe provenance për metrikat
- **Varësitë:** F02; F05/F06 për kosto orësh.
- **Pranimi:** Ruajtje e shumave pa dublim, FX historik dhe indikatorë MRR/ARR/margjina/CAC/LTV/churn/NRR/runway/ROI me unknown të veçantë.
- **Vlerësimi:** 8–14 javë-person.

## F09 — Simulator

- **Gjendja dhe ripërdorimi:** Mungon; ripërdor formulat financiare.
- **Qëllimi, rrjedha dhe UI:** Drejtori rregullon supozimet dhe krahason conservative/base/optimistic; menaxheri vetëm sipas delegimit.
- **DB, backend dhe kufiri:** Scenario versions, assumption sets, monthly projections; sensitivity, working capital, constraints dhe reverse planning; pa shkrim në ledger
- **Varësitë:** F08.
- **Pranimi:** 12/24/36/60 muaj të riprodhueshëm; target mbrapsht dhe kufizime të dokumentuara.
- **Vlerësimi:** 5–9 javë-person.

## F10 — Komercial

- **Gjendja dhe ripërdorimi:** Mungon; lidh objektivat dhe kampanjat te projektet.
- **Qëllimi, rrjedha dhe UI:** Menaxheri komercial ndjek lead→fitim→onboarding→retention/expansion; Drejtori sheh tregje dhe buxhete.
- **DB, backend dhe kufiri:** Leads/pipeline/customer/subscription/campaign; market pricing dhe currencies; analytics/support/payment vetëm sipas kufijve të aprovuar
- **Varësitë:** F01/F02/F05/F08; F14 për sinkronizim.
- **Pranimi:** Tregje dinamike, atribuim dhe dallim abonim/arkëtim; pa klientë shembull në Production.
- **Vlerësimi:** 6–10 javë-person.

## F11 — Executive dashboard

- **Gjendja dhe ripërdorimi:** Përmirësim i dashboard-it origjinal.
- **Qëllimi, rrjedha dhe UI:** Drejtori sheh portfolio, roadmap, kapacitet, financë, risk, komercial dhe aprovime; menaxheri scope të vet; drill-down i autorizuar.
- **DB, backend dhe kufiri:** Projections/read APIs me burim, freshness dhe caching sipas lejes; pa të dhëna sekrete nga counts ose search
- **Varësitë:** F01–F10/F12 sipas seksionit.
- **Pranimi:** Çdo KPI kryesor përputhet me rekordet e burimit dhe nuk llogaritet nga task count.
- **Vlerësimi:** 4–7 javë-person.

## F12 — Risk & vendime

- **Gjendja dhe ripërdorimi:** Mungon regjistri qendror.
- **Qëllimi, rrjedha dhe UI:** Pronari dokumenton probabilitet/ndikim/mitigim dhe review; Drejtori aprovon alternativën me evidencë. Pamje portfolio/projekti.
- **DB, backend dhe kufiri:** Risks, mitigations, decision records, alternatives dhe approval events; leje e ndarë për kosto e vendime sensitive
- **Varësitë:** F02/F03; F08 për impakt financiar.
- **Pranimi:** Risku lidhet me projekt dhe shkallëzim; vendimi ruan kontekst, alternativa, status dhe histori.
- **Vlerësimi:** 3–6 javë-person.

## F13 — AI Chief of Staff

- **Gjendja dhe ripërdorimi:** Fazë e ardhshme; pa infrastrukturë të verifikuar në HEAD.
- **Qëllimi, rrjedha dhe UI:** Drejtori pyet për strategji, staf, risk, forecast; përgjigjet citojnë burimet dhe pasigurinë. Panel, jo agent autonom.
- **DB, backend dhe kufiri:** Tools të autorizuara, audit/freshness, deterministic finance, propozime me miratim; mbrojtje prompt injection dhe redaktim të dhënash
- **Varësitë:** F11 + të dhëna të besueshme dhe role.
- **Pranimi:** Raporte ditore/javore/mujore dhe rekomandime me evidencë; nuk shkruan buxhet/HR/roadmap pa leje.
- **Vlerësimi:** 5–10 javë-person.

## F14 — Integrime

- **Gjendja dhe ripërdorimi:** Partial: Auth/Storage/email ekzistues; platformat e tjera jo të verifikuara.
- **Qëllimi, rrjedha dhe UI:** Admin i autorizuar konfiguron dhe kontrollon health; punëtori përdor referencat e rekordit ekzistues.
- **DB, backend dhe kufiri:** Adapters për GitHub, Teams, SharePoint, Jira kur relevant, calendar, payments, analytics, accounting; mapping/inbox/outbox, webhook verification, idempotency/retry/audit; pa lidhje të sajuar
- **Varësitë:** Entitetet burimore; F08/F10 sipas adapterit.
- **Pranimi:** Riprova nuk dublon rekordin; konflikti zgjidhet sipas burimit autoritativ; credential-et nuk dalin në log.
- **Vlerësimi:** 6–14 javë-person.
