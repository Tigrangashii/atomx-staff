# 03 — Arkitektura target

Parimi kryesor: **e njëjta aplikacion, i njëjti stack, i njëjti model sigurie**. AtomXStaff zgjerohet modul pas moduli. Nuk krijohet një sistem paralel.

## 1. Shtresat

```
Browser (Nuxt pages + Nuxt UI)
  │  lexim i thjeshtë nën RLS  ─────────────►  Supabase PostgREST (RLS, default deny)
  │  çdo shkrim i ndjeshëm
  ▼
Nitro server routes  server/api/<modul>/*
  │  identiteti nga sesioni (serverSupabaseUser), rikontroll i profilit aktiv dhe rolit
  ▼
RPC Postgres SECURITY INVOKER, EXECUTE vetëm për service_role
  │  validim, lock + CAS (revision), audit event, njoftim në të njëjtin transaksion
  ▼
Tabela me RLS + trigger guard (atomx_*_private)
```

Ky është modeli që përdorin tashmë HR dhe progresi mujor (`project_record_monthly_progress`). Të gjitha modulet e reja e ndjekin njësoj:
- `p_actor` vjen gjithmonë nga sesioni i verifikuar dhe kurrë nga body-ja.
- Konfliktet kthejnë `PT409` → HTTP 409.
- Llogaritjet financiare dhe të progresit janë **funksione deterministike** në `shared/utils/*` (të testueshme me `node:test`) ose në SQL. Kurrë nuk bëhen në UI apo nga një model AI.

## 2. Hierarkia e biznesit

```
company (një rresht: vizioni, misioni, monedha raportuese)
 └─ strategy_periods (vit, tremujor, muaj)
     └─ objectives (niveli: company/department/product/individual; parent_id)
         └─ key_results (baseline, target, current e derivuar nga matjet, drejtimi, njësia)
             └─ key_result_measurements (vlera, data, evidenca, statusi i verifikimit)
 objective_links ──► projects (ekzistuese, zgjeruar me project_type)
 projects
   ├─ project_phases (nga lifecycle_templates; plan/actual, buxhet, kritere hyrje/dalje, vendim)
   ├─ milestones (+ milestone_dependencies, roadmap_baselines)
   └─ work_items (type: epic|feature|task|subtask; parent_id; milestone_id; workflow_status)
        ├─ work_item_dependencies, acceptance_criteria, checklists, comments, attachments
        └─ time_entries ──► kosto (Faza E)
```

Rregulla:
- **Suksesi i objektivit** = funksion i KR-ve, sipas formulës së dokumentuar te [04](04-database-evolution.md). Nuk varet kurrë nga numri i detyrave të përfunduara.
- **Detyrat operative të përsëritura** lejohen pa projekt (`project_id` null, `category = operations`).
- **Një tabelë `work_items`** për epic/feature/task/subtask, në vend të katër tabelave. Kjo jep një workflow, një audit dhe një UI të vetme (D-006).

## 3. Rolet dhe lejet
- Ruhen `owner` (Drejtor), `manager` (HR) dhe `user` (punëtor). Kjo është baza, dhe RLS-i ekzistues varet prej saj.
- Delegimet e reja (p.sh. pronari i një KR-je, menaxheri i një projekti, financa) bëhen me **leje sipas burimit** (`owner_id` në rekord, `project_role` në `project_assignments`), jo me role të reja globale. Tabela `access_grants` shtohet vetëm kur të ketë nevojë reale (Faza D/E, D-004).
- Të dhënat konfidenciale (paga, kosto individuale, kontrata) mbahen në tabela të veçanta, me RLS që i lejon vetëm owner-it, dhe pa kolona të përziera në `profiles`.

## 4. Frontend
- Ruhet `layouts/default.vue`, sidebar-i dhe stili. Modulet e reja marrin hyrje të grupuara në sidebar sipas rolit, jo 14 lidhje të shpërndara.
- Faqet e reja: `/strategy` (OKR), tabs në `/projects/[id]` (Lifecycle, Roadmap, Punët), `/my-work`, `/finance`, `/management`. Secila krijohet vetëm kur backend-i i saj është real.
- Komponentët e rinj ripërdorin `hr/PageHeader`, `hr/EmptyState`, `hr/StateBadge`, `TableFooter` dhe `useHrPagination`.

## 5. Audit
- Rrjedhat HR kanë auditin e tyre (`hr_case_events`). Modulet e reja shkruajnë te një tabelë e përbashkët `business_events` (entiteti, id, veprimi, aktori, para/pas, arsyetimi), e lexueshme sipas lejes së entitetit dhe e pandryshueshme.

## 6. AI dhe integrimet (Faza H)
- AI lexon vetëm përmes server tools që respektojnë lejet e aktorit dhe citojnë burimin dhe freskinë e të dhënave. Nuk ka shkrim direkt: AI krijon vetëm propozime që kërkojnë aprovim.
- Integrimet kalojnë përmes `integration_connections` dhe `integration_sync_log` (idempotency key, retry, webhook signature). Nuk ka lidhje të sajuara kur mungojnë kredencialet.
