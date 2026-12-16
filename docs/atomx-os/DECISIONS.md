# Vendimet arkitekturore (ADR)

Formati: konteksti → vendimi → pasojat. Një vendim i ri nuk e fshin të vjetrin: e shënon si "zëvendësuar nga D-xxx".

## D-001: Ruhet stack-u dhe modeli i sigurisë ekzistues
- **Konteksti:** Nuxt 4 + Nuxt UI + Supabase funksionojnë në prodhim. Rrjedhat HR përdorin RPC `security invoker` të thirrura vetëm nga `service_role`, me aktorin nga sesioni.
- **Vendimi:** Të gjitha modulet e reja ndjekin të njëjtin model: shkrimet e ndjeshme bëhen përmes `server/api` → RPC, me CAS (`revision`, `PT409`). Leximet e thjeshta bëhen nën RLS. Nuk shtohen framework-e të reja.
- **Pasojat:** Një kufi i vetëm autorizimi, lehtësisht i testueshëm. Çdo modul ka nevojë si për migrim ashtu edhe për API.

## D-002: Vetëm DEV deri në aprovim eksplicit
- **Vendimi:** Migrimet dhe testet aplikohen vetëm në `ebupoipdgroxvxnexqqj`. Production (`nfoutdgkalussaycfmws`) nuk preket pa aprovim nga Drejtori.
- **Pasojat:** Çdo migrim ruhet si skedar në `supabase/migrations/`, me version të njëjtë me atë të regjistruar në DEV.

## D-003: Historia e migrimeve nis nga 2026-12-10
- **Konteksti:** DEV u importua pa historik migrimesh (`list_migrations` ishte bosh). Skedarët e vjetër `supabase/*_migration.sql` dhe `supabase/migrations/2026101*` përshkruajnë skemën ekzistuese.
- **Vendimi:** Skema ekzistuese trajtohet si baseline. Migrimet e reja regjistrohen nga `20261210065705_phase_a_security_hardening` e tutje. Skedarët e vjetër nuk riekzekutohen.

## D-004: Nuk shtohen role të reja globale
- **Konteksti:** `user_role` = owner (Drejtor), manager (**HR**), user. RLS-i dhe rrjedhat HR varen nga këto vlera. Prompti përmend menaxherë departamentesh, financë dhe marketing.
- **Vendimi:** Enum-i nuk ndryshohet. Përgjegjësitë e reja shprehen me leje sipas burimit (`owner_id` i KR-së/objektivit, rol brenda projektit). Tabela `access_grants` shtohet vetëm kur të kërkohet delegim real (financë, marketing), me vendim të ri.
- **Pasojat:** Asnjë rrjedhë HR nuk prishet. Disa veprime strategjike mbeten vetëm te owner-i derisa të miratohet delegimi.

## D-005: Progresi strategjik llogaritet vetëm nga KR-të e verifikuara
- **Vendimi:** Formula është në [04](04-database-evolution.md). Vlera e panjohur = `null`, jo 0. Progresi mujor ekzistues (% nga HR) ruhet si është, por nuk përdoret si sukses strategjik.

## D-006: Një tabelë `work_items` për epic/feature/task/subtask
- **Vendimi:** Përdoret një tabelë me `type` dhe `parent_id`, plus kufizime për hierarkinë e lejuar. Kjo jep një workflow, një audit dhe një UI.
- **Pasojat:** Kërkesat hierarkike bëhen me CTE rekursive dhe indekse në `parent_id`.

## D-007: Shumat dhe monedhat
- **Vendimi:** Shumat ruhen si `numeric(18,2)` + `currency char(3)` (EUR, CHF, USD). Konvertimi bëhet me `fx_rates` historike sipas datës së transaksionit, kurrë me kurs të fiksuar në kod.

## D-008: Funksionet `current_user_role()` dhe `is_owner()` mbeten të ekzekutueshme nga `authenticated`
- **Konteksti:** Advisor-i 0029 i shënon ende. Pas Fazës A, `anon` nuk ka më akses.
- **Vendimi:** Ky akses është i qëllimshëm. Politikat RLS i thërrasin me rolin `authenticated`, dhe funksionet kthejnë vetëm rolin e vetë thirrësit.
- **Rishikim:** Kur RLS-i të migrohet te `(select auth.uid())` + join me `profiles`, funksionet mund të kalojnë në skemë private.

## D-010: Një workflow me 4 statuse për të gjitha detyrat
- **Konteksti:** Plani i Drejtorit përshkruan një workflow inxhinierik me 9 hapa. Përdoruesi kërkoi 4 statuse të thjeshta (10 dhj 2026).
- **Vendimi:** Backlog → In Progress → In Review → Done për çdo kategori (`20261210090143_c2_four_status_workflow.sql`). Rregullat mbeten: kriteret, evidenca, shqyrtuesi, bllokimi. Detyrat ekzistuese u zhvendosën te statusi më i afërt.
- **Pasojat:** Workflow-t janë ende të konfigurueshme te `work_workflows`; 9 hapat mund të rikthehen me një migrim. `supabase/tests/c2_work_items.sql` dhe `supabase/seed/dev_demo_data.sql` janë shkruar për statuset e vjetra dhe duhet përditësuar para se të ekzekutohen sërish.

## D-011: Çfarë i dërgohet AI-së
- **Vendimi:** Vetëm Drejtori pyet. AI merr pyetjen dhe një përmbledhje të zgjedhur fushë për fushë: financat dhe shitjet në total, projektet, objektivat, prioritetet, ekipin (pa paga), faturat e hapura (pala, numri, shuma, afati) dhe regjistrin e rreziqeve. Nuk dërgohen kontaktet, pagat sipas personit, dokumentet HR, as përshkrimet e transaksioneve. AI nuk ka mjete shkrimi. Drejtori e miratoi dërgimin më 10 dhj 2026 dhe faturat më 14 dhj 2026.
- **Pasojat:** Fusha të reja shtohen vetëm te `assistantData`. Ofruesi është OpenRouter (modeli nga `OPENROUTER_MODEL`), jo Anthropic direkt.

## D-012: Pa integrime me platforma të jashtme
- **Vendimi (11 dhj 2026):** Nuk bëhen integrime me GitHub, kalendar, Teams, SharePoint, Jira, pagesa dhe analitika; ato që ishin ndërtuar u hoqën. Mbetet vetëm AI përmes OpenRouter.
- **Pasojat:** Dallon nga seksioni 19 i kërkesave të Drejtorit; ia vlen t'i konfirmohet atij. Kolona `work_items.github_url` mbetet e papërdorur.

## D-013: Vlerësimet e performancës nuk bëhen
- **Vendimi (11 dhj 2026):** Funksioni u ndërtua dhe u hoq me kërkesën e përdoruesit; tabela dhe funksionet u fshinë nga DEV (`i3_remove_performance_reviews`). Ekipet mbeten.
- **Pasojat:** Dallon nga seksioni 11 i kërkesave të Drejtorit; ia vlen t'i konfirmohet atij.

## D-014: Faturat
- **Vendimi (15 dhj 2026):** Faturat krijohen për projekte nga Drejtori. Drafti nuk ka numër; numri (AX-2026-001, rifillon çdo vit) jepet kur lëshohet, pa vrima. Lëshimi ruan të dhënat e kompanisë siç ishin dhe shton faturën te Financat si "e faturuar". TVSH-ja zgjidhet për çdo faturë, zbritja hiqet para TVSH-së. Fatura e lëshuar nuk ndryshohet, vetëm anulohet (numri nuk ripërdoret).
- **Pasojat:** Transaksioni te Financat mban totalin me TVSH, kështu që të ardhurat përfshijnë TVSH-në kur fatura ka të tillë. Duhen plotësuar emri ligjor, adresa dhe IBAN para faturës së parë.

## D-015: AI vetëm propozon rreziqe
- **Vendimi (15 dhj 2026):** "Analizo rreziqet" kthen sugjerime me arsye. Ato nuk ruhen vetë; Drejtori i shqyrton një nga një dhe i ruan me dorë. Kjo ndjek rregullin që AI nuk ndryshon regjistra pa miratim.

## D-016: Rreziqet i regjistron vetëm Drejtori
- **Vendimi (15 dhj 2026):** Më parë edhe HR mund të regjistronte rrezik, dhe pastaj nuk e shihte vetë. Tani vetëm Drejtori regjistron. Kush është caktuar përgjegjës i një rreziku e sheh dhe e përditëson vetëm atë; menyja "Rreziqet" shfaqet për HR dhe punonjësit vetëm kur kanë një të caktuar. Vendimet e menaxhimit mund t'i propozojë ende HR.
- **Pasojat:** Migrimi `20261215131526_k1_risks_director_only`; testi `supabase/tests/k1_risks_director_only.sql` 8/8. Vendimi i parë (HR raporton) ishte supozim i imi dhe nuk ishte konfirmuar nga Drejtori.

## D-017: Strategjia është e kufizuar edhe për HR
- **Vendimi (15 dhj 2026):** Vetëm Drejtori lexon gjithë strategjinë. HR, si punonjësit, lexon vetëm objektivat jo-draft që i takojnë ose ku zotëron një rezultat kyç. Menyja "Strategjia" shfaqet vetëm kur ka të tillë. Vizioni dhe misioni mbeten të dukshëm për stafin.
- **Pasojat:** Migrimi `20261215132652_k2_strategy_hr_limited` ndryshon `can_read_objective`; testi `supabase/tests/k2_strategy_hr_limited.sql` 5/5. Para kësaj HR e lexonte gjithë strategjinë, që ishte supozim imi, kundër kërkesës për të mbrojtur informacionin strategjik.

## D-018: AI propozon kush t'i marrë detyrat pa përgjegjës
- **Vendimi (15 dhj 2026):** Te Kapaciteti, vetëm Drejtori sheh butonin "Propozo përgjegjës". AI zgjedh vetëm mes anëtarëve të projektit (Drejtori dhe HR janë anëtarë të të gjithëve), sipas orëve të lira, ngarkesës dhe aftësive. Detyrat dhe njerëzit i marrin kode (D1, P2), kështu që AI nuk mund të shpikë person ose detyrë. Asgjë nuk caktohet vetë: butoni "Cakto" përdor endpoint-in ekzistues të caktimit.
- **Pasojat:** Nuk dërgohen pagat, kostot e punonjësve apo përshkrimet e detyrave; vetëm titulli, kategoria, prioriteti, orët e planifikuara dhe afati. Çdo kërkesë regjistrohet te `ai_requests`.
