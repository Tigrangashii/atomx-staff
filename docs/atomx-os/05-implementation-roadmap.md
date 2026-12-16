# 05 — Roadmap i implementimit

Çdo fazë dorëzohet si **vertical slice** i plotë: migrim në DEV → API → UI → leje → teste → verifikim me përdoruesit realë të DEV-it (Lumbardh owner, Naim manager/HR, Tigran user) → dokumentim. Nuk kalohet te faza tjetër pa e verifikuar të mëparshmen.

| Faza | Përmbajtja | Varet nga | Statusi |
|---|---|---|---|
| **A** | Stabilizim: typecheck, `npm test`, hardening i DB-së, bllokim i profilit joaktiv, gjenerim tipash nga DEV, disiplinë migrimesh, teste RLS me role reale | — | Në punë |
| **B1** | OKR: periudha, objektiva, KR, matje me evidencë, verifikim, aprovim, progres nga KR | A | ✔ DEV |
| **B2** | Klasifikimi i projekteve (7 lloje) + lidhja objektiv↔projekt | B1 | ✔ DEV |
| **B3** | Lifecycle: shabllone (produkt 12 faza, klient 15 hapa), instanca fazash, kritere dhe vendime | B2 | ✔ DEV |
| **C1** | Milestones, varësi, baseline i roadmap-it, timeline | B3 | ✔ DEV |
| **C2** | Work items (epic→subtask), workflow sipas kategorisë, kritere pranimi, komente | C1 | ✔ DEV |
| **C3** | Critical path dhe forecast me pasiguri | C2 + D1 | |
| **D1** | Departamente/ekipe, aftësi, orare, kapacitet javor (orari − pushime − festa), alokime | C2 | ✔ DEV |
| **D2** | Hapësira ime: sot/javën nga detyrat, afatet, bllokimet; raporti ditor pa dyfishim | D1 | ✔ DEV |
| **E1** | Financa: regjistër kostosh dhe të ardhurash, fatura/pagesa, FX, buxhet kundrejt aktuales, metrika me formula | B2, D1 | |
| **E2** | Simulimi 12–60 muaj, 3 skenarë, ndjeshmëri, reverse planning | E1 | |
| **F** | Komercial: tregje, leads, pipeline, klientë, abonime, kampanja | B1, E1 | |
| **G** | Risk dhe vendime + Executive dashboard me drill-down | B–F | |
| **H** | Kufij integrimesh (GitHub, kalendar…), pastaj AI Chief of Staff | G | |

## Faza A: detajet
1. Rregullimi i `nuxt.config.ts` që typecheck-u të kalojë.
2. `auth.ts` verifikon sesionin me `getUser()`. `permissions.ts` refuzon profilin joaktiv ose që mungon, dhe e çkyç përdoruesin.
3. Migrimi `phase_a_security_hardening`: search_path dhe revoke te funksionet SECDEF.
4. `scripts/generate-database-types.mjs` lejon DEV dhe Production me një allowlist eksplicite.
5. `npm test` (`node:test`) me teste për funksionet ekzistuese në `shared/utils`.
6. `scripts/verify-dev-rls.sql` / test: kontrolle RLS me identitetet reale të DEV-it (lexim/shkrim i lejuar dhe i refuzuar), brenda një transaksioni me `rollback`.
7. Përditësimi i `IMPLEMENTATION_STATUS.md`.

Jashtë Fazës A, por të regjistruara si borxh teknik: zëvendësimi i `xlsx`, konsolidimi i skedarëve të vjetër `supabase/*_migration.sql` dhe mbrojtja nga fjalëkalimet e rrjedhura (cilësim në Supabase Dashboard).
