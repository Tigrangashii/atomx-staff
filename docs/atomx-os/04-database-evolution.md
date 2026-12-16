# 04 — Evolucioni i databazës

## Rregulla për çdo migrim
1. Skedar i ri `supabase/migrations/<YYYYMMDDHHMMSS>_<emri>.sql`. Nuk ndryshohet migrim i aplikuar.
2. Aplikohet **vetëm në DEV** (`ebupoipdgroxvxnexqqj`) dhe regjistrohet në historinë e migrimeve. Production kërkon aprovim eksplicit.
3. Vetëm aditiv: `create`, `add column … default`, `create policy`. Nuk ka `drop` të të dhënave, `truncate` apo ndryshim tipi destruktiv.
4. RLS aktivizohet në krijim, me default deny. Grant-et janë minimale. Shkrimet e ndjeshme bëhen me RPC `security invoker` + `revoke … from public, anon, authenticated` + `grant execute … to service_role`.
5. `set search_path = pg_catalog, public` në çdo funksion. Konfliktet kthejnë `PT409`.
6. Shumat ruhen si `numeric(18,2)` + `currency char(3)`, kurrë si float. Vlerat e panjohura ruhen si `null` me status eksplicit, **kurrë 0**.
7. Për çdo FK dhe filtër të shpeshtë krijohet indeks.

## Plani sipas fazave

### Faza A: stabilizimi (pa tabela të reja)
- `20261210090000_phase_a_security_hardening.sql`: fiksim i `search_path` te `set_updated_at` dhe `company_settings_set_updated_at`; `revoke execute` nga `anon` te `current_user_role`, `is_owner` dhe `handle_new_user`; `revoke` nga `authenticated` te `handle_new_user` (është trigger dhe nuk thirret si RPC).

### Faza B: strategjia, klasifikimi dhe lifecycle
- `company_profile` (1 rresht): vizioni, misioni, `reporting_currency`.
- `strategy_periods`: `kind` annual|quarter|month, `starts_on`, `ends_on`, `parent_id`.
- `objectives`: `period_id`, `parent_id`, `level` company|department|product|individual, `department_id`, `owner_id`, `title`, `description`, `status` draft|proposed|approved|active|closed|cancelled, `confidence` 0–1 nullable, `revision`, `approved_by` dhe `approved_at`.
- `key_results`: `objective_id`, `owner_id`, `metric_kind` number|percent|currency, `unit`, `currency`, `direction` increase|decrease|maintain, `baseline`, `target`, `due_on`, `weight`, `revision`.
- `key_result_measurements`: `value`, `measured_on`, `evidence_note`, `evidence_url`, `submitted_by`, `verified_by` dhe `verified_at`, `status` submitted|verified|rejected.
- `objective_project_links`, `objective_dependencies`.
- `projects`: shtohen `project_type` (7 vlera, default `internal_operations` për rreshtat ekzistues, me shënim që duhet rishikuar) dhe `lifecycle_template_id`.
- `lifecycle_templates`, `lifecycle_template_phases`, `project_phases`: plan/actual, buxheti si numeric+currency, kriteret, `decision` proceed|pause|pivot|terminate.
- `business_events` (audit i përbashkët).

**Formula e progresit të KR-së** (deterministike, në `shared/utils/okr.ts`):
- Për `increase`/`decrease`: `progress = clamp((current − baseline) / (target − baseline), 0, 1)`.
- `current` = matja e fundit **e verifikuar**. Nëse nuk ka matje të verifikuar, progresi është `null` ("pa të dhëna"), jo 0.
- Për `maintain`: 1 nëse vlera e fundit e verifikuar respekton pragun, përndryshe 0.
- Progresi i objektivit = mesatarja e ponderuar e KR-ve që kanë progres. Shfaqet edhe mbulimi, p.sh. "2 nga 3 KR me të dhëna".

### Faza C: roadmap dhe detyrat
`milestones`, `milestone_dependencies`, `roadmap_baselines` (snapshot JSONB i pandryshueshëm + arsyetim), `workflow_definitions`, `work_items`, `work_item_dependencies`, `work_item_criteria`, `work_item_comments`, `work_item_attachments` (Storage `project-files`), `work_item_checklist`.

### Faza D: kapaciteti
`teams`, `team_members`, `skills`, `profile_skills`, `work_schedules`, `allocations` (përqindje me periudhë), `employment_costs` (vetëm owner, tabelë e ndarë).

### Faza E: financa dhe simulimi
`currencies`, `fx_rates` (data, burimi), `cost_entries` (planned|committed|accrued|invoiced|paid), `cost_allocations`, `revenue_entries`, `invoices`, `payments`, `budgets`, `time_entries`, `scenarios`, `scenario_assumptions`, `scenario_results`.

### Faza F–H
`customers`, `leads`, `pipeline_stages`, `subscriptions`, `markets`, `campaigns`; `risks`, `decisions`; `integration_connections`, `integration_sync_log`, `ai_tool_runs`, `ai_proposals`.
