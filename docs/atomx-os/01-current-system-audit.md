# 01 — Auditi i sistemit aktual

Data e auditit: 2026-12-10. Baza: commit `f67f6ba` në `main`. Working tree-i kishte vetëm dokumentet e planifikimit në `docs/atomx-os/`. DB e kontrolluar: **AtomXStaff Dev** (`ebupoipdgroxvxnexqqj`, eu-west-3, Postgres 17). Production (`nfoutdgkalussaycfmws`) nuk u prek.

Gjithçka më poshtë u verifikua direkt nga kodi ose nga katalogu i DB-së. Aty ku diçka nuk u verifikua, kjo thuhet shprehimisht.

## 1. Teknologjia dhe arkitektura

| Shtresa | Gjendja e verifikuar |
|---|---|
| Framework | Nuxt 4.5.1 (Vue 3, Vite, Nitro), TypeScript, SPA + server routes në `server/api/` |
| UI | Nuxt UI 4.10 (`UDashboardGroup`, `UDashboardSidebar`, `UButton`, `UModal`…), Tailwind 4, ikonat `i-lucide-*`, stilet në `app/assets/css/main.css` |
| Auth | `@nuxtjs/supabase` 2.0.9, Supabase Auth me email/fjalëkalim dhe ftesa (`auth/confirm.vue`); `redirect: false`, mbrojtja bëhet me middleware |
| DB | Supabase Postgres 17 me RLS në të 18 tabelat `public`; logjika e ndjeshme kalon në RPC `SECURITY INVOKER` që thirren vetëm nga `service_role` |
| Storage | 5 bucket-e private: `company-documents`, `hr-documents`, `medical-certificates`, `project-files`, `staff-photos` |
| Email | Brevo (`server/utils/brevo.ts`), shtesë pas commit-it, me log te `email_logs` |
| Të tjera | PWA (`plugins/pwa.client.ts`, manifest), PDF me `jspdf`, Excel me `xlsx` 0.18.5, kalendar me FullCalendar |
| Deploy | Vercel (`.vercel`, `VERCEL_OIDC_TOKEN` në `.env.local`); nuk ka CI në repo |

### Modeli i të dhënave në frontend
- Faqet lexojnë direkt me `useSupabaseClient()` nën RLS (p.sh. `projects/index.vue` bën `insert/update/delete` direkt në `projects`).
- Veprimet e ndjeshme (rastet HR, pushimet, raportet, stafi, progresi) shkojnë te `$fetch('/api/...')`. Serveri merr identitetin nga sesioni (`serverSupabaseUser`), e rikontrollon profilin (`is_active`, `role`) dhe thërret RPC-në me `p_actor`.
- Nuk ka store global (Pinia). Gjendja mbahet lokalisht në faqe ose në composables (`useHrWorkflow`, `useHrPagination`…).

## 2. Rolet dhe autorizimi

- Enum `user_role`: `owner` (Drejtori), `manager` (**HR**, jo menaxher departamenti), `user` (punëtor).
- Në DEV ka 3 profile reale aktive: Lumbardh `owner`, Naim `manager`, Tigran `user`. Asnjëri nuk ka departament apo pozitë të plotësuar.
- `app/middleware/auth.ts` kontrollon vetëm `useSupabaseUser()` lokal. `permissions.ts` kufizon `/staff`, `/reports/team` dhe `/leaves/calendar` për owner/manager, dhe `/projects*` për ata që janë të caktuar në projekt. **Profili joaktiv nuk bllokohet në middleware**: bllokohet vetëm në API dhe RLS, aty ku kontrollohet `is_active`.
- RLS: 60 politika. Helper-at `current_user_role()` dhe `is_owner()` janë `SECURITY DEFINER`.
- Advisor-i i sigurisë në DEV gjeti 4 lloje problemesh:
  1. `current_user_role`, `is_owner` dhe `handle_new_user` mund të ekzekutohen nga `anon`.
  2. `set_updated_at` dhe `company_settings_set_updated_at` kanë `search_path` të ndryshueshëm.
  3. Mbrojtja nga fjalëkalimet e rrjedhura është e çaktivizuar.
  4. Edhe `authenticated` mund t'i ekzekutojë këto funksione. Kjo është e nevojshme për RLS te `current_user_role` dhe `is_owner`, por jo te `handle_new_user`.

## 3. Modulet ekzistuese

| Moduli | Skedarët kryesorë | Gjendja |
|---|---|---|
| Dashboard | `app/pages/index.vue` | Funksional. Numërime të stafit, prezencës dhe pushimeve. Nuk ka strategji, financë apo risk. |
| Stafi | `pages/staff/index.vue`, `server/api/staff/*` | Funksional. Ftesë, editim, fshirje, foto private. Nuk ka aftësi, orare apo kosto. |
| Departamentet | tabela `departments` | Ekziston, por është **bosh** dhe pa UI të dedikuar. |
| Projektet | `pages/projects/index.vue`, `[id].vue`, `progress.vue`, `server/api/projects/[id]/*` | Funksional. CRUD (vetëm owner), caktime, foldera/skedarë, përshkrim i detajuar, **progres mujor në % të futur nga HR** (`projects.monthly_progress` JSONB me histori). Nuk ka lloj projekti, lifecycle, milestones apo detyra. |
| Raporti ditor | `pages/reports/*`, `server/api/reports/request.post.ts` | Funksional. Raporti ka `project_name` **tekst** (jo FK), `completed_tasks` tekst dhe `hours_worked`. Kalon në workflow HR me rishikim dhe korrigjim. |
| Prezenca | `pages/attendance/index.vue` | Funksionale. Check-in/out dhe pushime pune. Nuk lidhet me detyrat. |
| Pushimet dhe HR | `pages/leaves/*`, `server/api/hr/*`, `server/api/leaves/*`, `docs/hr-workflows.md` | Funksionale dhe e audituar (`hr_cases`, `hr_case_events`, CAS me `revision`, `PT409`). Përfshin pushimet, pajisjet, disiplinën dhe zbritjet e ditëve. |
| Cilësimet | `pages/settings/index.vue` | Orari i punës, dokumentet e kompanisë, festat zyrtare. |
| Njoftimet | tabela `notifications`, `server/api/notifications/*` | Funksionale. Ziles në header i shfaqen njoftimet e veta. |

## 4. Funksione që mungojnë plotësisht
OKR dhe strategjia, klasifikimi i projekteve, lifecycle, roadmap dhe milestones, detyrat (task engine), kapaciteti dhe aftësitë, financa (kosto, të ardhura, fatura, FX), simulimet, komercialja (leads, klientë, abonime), regjistri i rrezikut dhe i vendimeve, AI dhe integrimet GitHub/Teams/kalendar/kontabilitet.

## 5. DB DEV: gjendja e verifikuar
- 18 tabela, të gjitha me RLS. Rreshtat ekzistues: `profiles` 3, `projects` 1 (`TEST`, me Naim dhe Tigran të caktuar), `project_assignments` 2, `notifications` 2. Të gjitha tabelat e tjera janë bosh.
- Skema `atomx_hr_private` mban guard-et dhe trigger-at e brendshëm.
- **Historia e migrimeve (`supabase_migrations`) është bosh.** Skema u importua pa historik. Migrimet e reja duhet të regjistrohen nga ky moment.
- Extension-et e instaluara: `pgcrypto`, `uuid-ossp`, `btree_gist`, `pg_stat_statements`, `supabase_vault`.

## 6. Testet, cilësia dhe borxhi teknik
- **Nuk ka teste automatike** në HEAD dhe nuk ka script `npm test`. `supabase/tests/` ekziston, por është bosh.
- **`npm run typecheck` dështon në HEAD**: `nuxt.config.ts` → `redirectOptions` i mungon `login` (kërkohet nga tipat e `@nuxtjs/supabase` 2.0.9).
- `xlsx` 0.18.5 ka cenueshmëri të njohura (prototype pollution, ReDoS) dhe nuk merr më përditësime në npm.
- `scripts/generate-database-types.mjs` lejon vetëm host-in e Production. Gjenerimi i tipave nga DEV bllokohet.
- Migrimet e vjetra janë skedarë `supabase/*_migration.sql` jashtë folderit `migrations/`. Historia është e përzier.
- `daily_reports.project_name` është tekst dhe jo FK te `projects`.
- **Rrezik operativ:** `.env` lokal lidhet me DEV, por me çelës **live** të Brevo. Testimi i rrjedhave që dërgojnë email (pushime, raste HR, ftesa) u dërgon email të vërtetë njerëzve realë të DEV-it.
- Folderat bosh `server/api/time`, `server/api/workforce` dhe `tests` kanë mbetur nga një version i hedhur poshtë. Nuk kanë efekt.

## 7. Integrimet e verifikuara
Supabase (Auth, DB, Storage), Brevo (email) dhe Vercel (deploy). GitHub, Teams, SharePoint, Jira, kalendari, pagesat, analytics dhe kontabiliteti **nuk ekzistojnë**.
