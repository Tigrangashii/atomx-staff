# 02 — Gap analysis: sistemi aktual kundrejt sistemit target

Legjenda e klasifikimit:
- **IF**: e implementuar dhe funksionale
- **IP**: e implementuar, por kërkon përmirësim
- **PJ**: e implementuar pjesërisht
- **MU**: mungon dhe duhet implementuar
- **KO**: ekziston dhe duhet konsoliduar
- **AR**: e ardhshme, nuk implementohet ende

Seksionet (§) i referohen promptit të Drejtorit. Kolona "Faza" lidhet me [05-implementation-roadmap.md](05-implementation-roadmap.md).

| § | Funksionaliteti | Gjendja | Evidenca në repo/DB | Çfarë duhet | Faza |
|---|---|---|---|---|---|
| 2 | Auditi dhe dokumentimi | PJ | `docs/hr-workflows.md`, drafte në `docs/atomx-os/` | Dokumentet 01–06, status dhe vendime | A |
| 3 | Typecheck, teste, migrime të versionuara | IP | typecheck dështon; asnjë test; historia e migrimeve bosh në DEV | Rregullim i tipave, `npm test`, migrime të regjistruara | A |
| 21 | Autorizimi në backend dhe DB | IP | RLS 60 politika, RPC vetëm `service_role`; advisor: SECDEF i ekzekutueshëm nga anon, search_path | Hardening, bllokim i profilit joaktiv në middleware, teste RLS me role reale | A |
| 4 | Hierarkia Company → … → Business Results | MU | Nuk ka entitete strategjie, milestone apo task | Zinxhir FK nga objektivi te detyra | B–C |
| 5 | OKR (vizion, objektiva, KR, matje, aprovime) | MU | — | `strategy`, `objectives`, `key_results`, matje me evidencë, aprovim | B |
| 6 | Klasifikimi i projekteve (7 lloje) | MU | `projects` pa lloj | `project_type` në tabelën ekzistuese, shabllone | B |
| 7 | Lifecycle i produktit (12 faza) | MU | — | Shabllone fazash të konfigurueshme dhe instanca për projekt | B |
| 8 | Lifecycle i projektit të klientit | MU | — | Shabllon i veçantë, plus kontrata dhe arkëtime në E/F | B + E |
| 9 | Roadmap, Gantt, baseline, critical path | MU | `monthly_progress` (%) nuk është roadmap | Milestones, varësi, baseline, forecast me pasiguri | C |
| 10 | Task management | MU | `daily_reports.completed_tasks` është tekst i lirë | `work_items` (epic/feature/task/subtask), workflow, kritere pranimi | C |
| 10 | Raportet ditore | IF / KO | workflow HR funksional | Ruhet. Më vonë lidhet me detyrat për të mos dyfishuar hyrjen | C–D |
| 11 | Departamente dhe ekipe | PJ | `departments` bosh, pa UI | UI departamentesh, ekipe, aftësi | D |
| 11 | Orari, pushimet, kapaciteti | PJ | `company_settings` (orari), pushime/festa funksionale | Kapacitet javor = orar − pushime − festa; alokime | D |
| 11 | Kosto konfidenciale e punonjësit | MU | — | Tabelë e ndarë, e lexueshme vetëm nga owner | D/E |
| 12 | Hapësira personale e punonjësit | PJ | Dashboard, raporti ditor, njoftimet | "Sot/javën" nga detyrat, afatet, bllokimet | D |
| 13 | Financa menaxheriale, FX EUR/CHF/USD | MU | — | Regjistër kostosh dhe të ardhurash, faturë/pagesë, FX historik, metrika me formula | E |
| 14 | Simulimi dhe reverse planning | MU | — | Motor deterministik, skenarë, ndjeshmëri | E |
| 15 | Rritja komerciale | MU | — | Leads, pipeline, klientë, abonime, tregje | F |
| 16 | Executive dashboard | PJ | `index.vue`: numërime HR | Pamje portofoli me drill-down nga të dhënat reale | G |
| 17 | Regjistri i rrezikut dhe vendimeve | MU | — | `risks`, `decisions` me histori | G |
| 18 | AI Chief of Staff | AR | Nuk ka infrastrukturë | Projektim i shtresës pas themeleve të të dhënave | H |
| 19 | GitHub, Teams, kalendar, pagesa, kontabilitet | MU / AR | Vetëm Brevo dhe Supabase | Kufij integrimi, aktivizim kur ka kredenciale | H |
| 20 | UX: kërkim global, command palette, filtra | PJ | Nuxt UI ekziston, por pa kërkim global | Shtohet progresivisht pas entiteteve të reja | C–G |
| 23 | Teste dhe gatishmëri për prodhim | MU | — | Unit, RLS me role reale, regresion, build | A dhe çdo fazë |
| 24 | Ndjekja e implementimit | MU | — | `IMPLEMENTATION_STATUS.md`, `DECISIONS.md` | A |

## Mospërputhje dhe rreziqe të identifikuara
1. **Kuptimi i rolit `manager`.** Në kod `manager` = HR. Prompti flet për "department managers", "finance staff" dhe "marketing staff", që nuk ekzistojnë si role. Ndryshimi i enum-it do të prishte RLS dhe rrjedhat HR. Vendimi është te [DECISIONS.md](DECISIONS.md) D-004.
2. **Progresi mujor (%) i futur me dorë** bie ndesh me parimin "progresi nga KR, jo nga ndjesia ose detyrat". Ruhet si i tillë (është funksional dhe i audituar) dhe nuk përdoret si matës i suksesit strategjik.
3. **Çelësi live i Brevo në DEV.** Testet me të dhëna reale mund të dërgojnë email të vërtetë.
4. **Historia e migrimeve në DEV është bosh.** Pa disiplinë të re, DEV dhe Production do të ndryshojnë pa gjurmë.
