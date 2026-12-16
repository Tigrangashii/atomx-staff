import { test } from "node:test";
import assert from "node:assert/strict";
import { monthlyReport, weeklyReport } from "../shared/utils/reports.ts";

const task = (title, extra) => ({
  project_id: "p",
  title,
  status: "in_progress",
  assignee_id: "u",
  due_date: null,
  completed_on: null,
  blocked_reason: null,
  ...extra,
});

test("the week covers seven days back and seven ahead", () => {
  const text = weeklyReport({
    today: "2026-12-10",
    projects: [{ id: "p", name: "Framic" }],
    people: { u: "Tigran" },
    tasks: [
      task("brenda", { status: "done", completed_on: "2026-12-04" }),
      task("e vjetër", { status: "done", completed_on: "2026-12-03" }),
      task("vonë", { due_date: "2026-12-09" }),
      task("javën tjetër", { due_date: "2026-12-17" }),
      task("më vonë", { due_date: "2026-12-18" }),
      task("e anuluar", { status: "cancelled", due_date: "2026-12-01" }),
    ],
    milestones: [],
    risks: [],
    decisions: [
      { title: "pret", status: "proposed", decided_on: null },
      { title: "po", status: "approved", decided_on: "2026-12-10" },
    ],
  });
  assert.match(
    text,
    /DETYRA TË PËRFUNDUARA \(1\)\n- brenda \(Framic, Tigran\)/,
  );
  assert.match(text, /ME VONESË \(1\)\n- vonë/);
  assert.match(text, /AFATET E 7 DITËVE TË ARDHSHME \(1\)\n- javën tjetër/);
  assert.match(text, /VENDIME TË MARRA \(1\)\n- po: aprovuar/);
  assert.match(text, /RREZIQE TË REJA \(0\)\nAsgjë\./);
});

const entry = (extra) => ({
  id: "e",
  kind: "revenue",
  category: "project",
  stage: "paid",
  amount: 1000,
  currency: "EUR",
  entry_date: "2026-11-05",
  paid_on: "2026-11-06",
  project_id: "p",
  allocations: [],
  ...extra,
});
const month = (entries, m = "2026-11") =>
  monthlyReport({
    today: "2026-12-10",
    month: m,
    reporting: "EUR",
    entries,
    rates: [],
    projects: [{ id: "p", name: "Framic" }],
  });

test("the month shows figures, costs and projects", () => {
  const text = month([
    entry({}),
    entry({ kind: "cost", category: "software", amount: 300 }),
  ]);
  assert.match(text, /Të ardhurat: 1'000\.00 EUR \(muaji para: e panjohur\)/);
  assert.match(text, /Fitimi: 700\.00 EUR/);
  assert.match(text, /- Abonime softuerike: 300\.00 EUR/);
  assert.match(text, /- Framic: të ardhura 1'000\.00 EUR, kosto 300\.00 EUR/);
});

test("an empty month is unknown, not zero", () => {
  const text = month([], "2026-10");
  assert.match(text, /Të ardhurat: e panjohur/);
  assert.doesNotMatch(text, /0\.00 EUR/);
});

test("the running month is marked and unpaid invoices are counted", () => {
  const text = month(
    [entry({ stage: "invoiced", paid_on: null, entry_date: "2026-12-01" })],
    "2026-12",
  );
  assert.match(text, /muaji ende nuk ka mbaruar/);
  assert.match(text, /Rrjedha e parasë: e panjohur/);
  assert.match(text, /Fatura të papaguara sot: 1, 1'000\.00 EUR/);
});
