# 06 — Testimi dhe gatishmëria për prodhim

## Nivelet e testimit
| Niveli | Mjeti | Ku |
|---|---|---|
| Unit: formula, validime, kalkulime | `node --test` | `tests/*.test.mjs` (importon `shared/utils/*.ts` me `--experimental-strip-types` të Node 24) |
| Tipat | `npm run typecheck` | vue-tsc + tsc |
| Build | `npm run build` | Nitro/Vite |
| RLS dhe RPC me role reale | SQL në DEV brenda `begin … rollback`, me `set local role authenticated` + `request.jwt.claims` të përdoruesve realë | `supabase/tests/*.sql` |
| API | Thirrje të autentifikuara në dev server lokal të lidhur me DEV | manual + skript sipas fazës |
| E2E / UI | Browser-i i aplikacionit (pane) me llogaritë reale të DEV-it | sipas fazës, me screenshot si evidencë |

## Rregullat
- Testet RLS nuk lënë të dhëna: çdo kontroll bëhet në transaksion që mbyllet me `rollback`.
- Të dhënat e verifikimit funksional në DEV janë të dhëna **reale biznesi** që i fut përdoruesi ose që miratohen. Nuk shtohen klientë, metrika apo paga fiktive. Kur nevojitet rekord testi, emërtohet qartë me prefiksin `[TEST]` dhe fshihet pas verifikimit.
- Rrjedhat që dërgojnë email nuk testohen ndaj përdoruesve realë pa paralajmërim, sepse çelësi i Brevo në `.env` është live.
- Një test nuk çaktivizohet dhe një validim nuk dobësohet për të kaluar.

## Portat para prodhimit (për çdo fazë)
1. Typecheck, testet dhe build-i kalojnë.
2. Testet RLS kalojnë për owner, manager dhe user, plus për profil joaktiv.
3. Advisor-i i sigurisë në DEV nuk ka gjetje të reja.
4. Migrimet janë rishikuar dhe janë aditive. Plani i rollback-ut është i dokumentuar.
5. **Aprovim eksplicit nga Drejtori/pronari** për të aplikuar migrimet në Production dhe për deploy.
