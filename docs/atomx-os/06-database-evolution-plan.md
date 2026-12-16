# Evolucioni i databazës
Baza: `profiles`, `departments`, `projects`, `project_assignments`, prezenca/pushimet/raportet dhe politikat ekzistuese HR. Përdor UUID/FK të entiteteve ekzistuese. Mos ndrysho skemat e menaxhuara Auth/Storage.
1. A: manifesti i baseline nga DEV/schema-only; krahasim katalogu, restore i izoluar dhe prova e migrimit incremental. Mos riluaj bootstrap-in mbi DEV ekzistues.
2. B/C: objektivat/KR/observime/aprovime; klasifikim projekti dhe shabllone të versionuara; faza e realizime, milestones, work items dhe grafik pa cikle. FK të së njëjtës fushë, CAS dhe evente në transaksion.
3. D: ekipe/aftësi/orare/alokime me periudha; kosto private në tabelë të ndarë nga profili.
4. E/F: regjistër menaxherial dhe alokime, FX historik, skenarë versionuar dhe rezultate të riprodhueshme; identitete CRM/abonimi me burim të dallueshëm nga pagesat.
5. G/H: risk/vendime, projections të autorizuara, audit integrimi dhe propozime AI pa të drejta shkrimi automatike.
Për çdo migrim: DB target allowlist DEV, pa data Production, RLS me default deny, GRANT minimal, indekse për FK/filtra/paging, audit pa të dhëna sekrete dhe rollback i planifikuar. Mos përdor JSON për të shmangur integritetin referencial.
