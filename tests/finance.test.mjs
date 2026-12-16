import { test } from "node:test";
import assert from "node:assert/strict";
import {
  budgetUse,
  byProject,
  convertCents,
  cashMoves,
  financeReport,
  formatMoney,
  previousMonth,
} from "../shared/utils/finance.ts";

const rates = [
  { currency: "CHF", rate_date: "2026-01-01", eur_per_unit: 1.05 },
  { currency: "CHF", rate_date: "2026-06-01", eur_per_unit: 1.1 },
];
let n = 0;
const e = (extra) => ({
  id: String(++n),
  kind: "cost",
  category: "software",
  stage: "accrued",
  amount: 100,
  currency: "EUR",
  entry_date: "2026-03-10",
  paid_on: null,
  project_id: null,
  allocations: [],
  ...extra,
});
const report = (entries, extra = {}) =>
  financeReport({
    entries,
    rates,
    reporting: "EUR",
    year: 2026,
    today: "2026-12-10",
    balance: null,
    ...extra,
  });
const value = (r, key) => r.metrics.find((m) => m.key === key).value;

test("conversion uses the historical rate of the date", () => {
  assert.equal(convertCents(100, "CHF", "EUR", "2026-03-01", rates), 10500);
  assert.equal(convertCents(100, "CHF", "EUR", "2026-07-01", rates), 11000);
  assert.equal(convertCents(105, "EUR", "CHF", "2026-03-01", rates), 10000);
});

test("without a rate the amount is unknown, not zero", () => {
  assert.equal(convertCents(100, "USD", "EUR", "2026-03-01", rates), null);
  assert.equal(convertCents(100, "CHF", "EUR", "2025-12-31", rates), null);
  const r = report([e({ currency: "USD" })]);
  assert.equal(value(r, "operating_profit"), null);
  assert.equal(r.missingRates, 1);
});

test("planned, committed and void amounts are not counted as spent", () => {
  const r = report([
    e({ stage: "planned" }),
    e({ stage: "committed" }),
    e({ stage: "void" }),
    e({ stage: "accrued" }),
  ]);
  assert.equal(value(r, "operating_profit"), -100);
});

test("gross and operating margin", () => {
  const r = report([
    e({ kind: "revenue", category: "project", amount: 1000 }),
    e({ category: "infrastructure", amount: 200 }),
    e({ category: "salaries", amount: 300 }),
  ]);
  assert.equal(value(r, "gross_profit"), 800);
  assert.equal(value(r, "gross_margin"), 0.8);
  assert.equal(value(r, "operating_profit"), 500);
  assert.equal(value(r, "operating_margin"), 0.5);
});

test("margins are unknown without revenue", () => {
  assert.equal(value(report([e({})]), "gross_margin"), null);
});

test("cents add up exactly", () => {
  const r = report(
    [0.1, 0.2, 0.3].map((amount) =>
      e({ kind: "revenue", category: "project", amount }),
    ),
  );
  assert.equal(value(r, "revenue"), 0.6);
});

test("cash flow follows the payment date, profit the transaction date", () => {
  const r = report([
    e({
      stage: "paid",
      entry_date: "2025-12-20",
      paid_on: "2026-01-05",
      amount: 50,
    }),
  ]);
  assert.equal(value(r, "operating_profit"), null);
  assert.equal(value(r, "cash_flow"), -50);
});

test("MRR, burn and runway need real data", () => {
  const empty = report([]);
  assert.equal(value(empty, "mrr"), null);
  assert.equal(value(empty, "burn"), null);
  assert.equal(value(empty, "runway"), null);
  const paid = (month, amount) =>
    e({
      stage: "paid",
      entry_date: `2026-${month}-05`,
      paid_on: `2026-${month}-05`,
      amount,
    });
  const r = report(
    [
      paid("09", 1000),
      paid("10", 1000),
      paid("11", 1000),
      e({
        kind: "revenue",
        category: "subscription",
        amount: 400,
        entry_date: "2026-11-01",
      }),
    ],
    { balance: { as_of: "2026-12-01", amount: 6000, currency: "EUR" } },
  );
  assert.equal(value(r, "mrr"), 400);
  assert.equal(value(r, "arr"), 4800);
  assert.equal(value(r, "burn"), 1000);
  assert.equal(value(r, "runway"), 6);
});

test("shared costs are split without losing or doubling cents", () => {
  const rows = byProject(
    [
      e({
        amount: 100,
        allocations: [
          { project_id: "a", percent: 33.33 },
          { project_id: "b", percent: 33.33 },
        ],
      }),
    ],
    rates,
    "EUR",
    2026,
  );
  const total = rows.reduce((s, r) => s + Math.round(r.costs * 100), 0);
  assert.equal(total, 10000);
  assert.equal(rows.find((r) => r.projectId === null).costs, 33.34);
});

test("a fully allocated cost leaves nothing with the company", () => {
  const rows = byProject(
    [e({ allocations: [{ project_id: "a", percent: 100 }] })],
    rates,
    "EUR",
    2026,
  );
  assert.equal(rows.length, 1);
});

test("budget use counts commitments and stays unknown without a budget", () => {
  assert.deepEqual(budgetUse(1000, 600, 200), {
    used: 800,
    left: 200,
    share: 0.8,
  });
  assert.equal(budgetUse(null, 600, 0), null);
});

test("formatting", () => {
  assert.equal(formatMoney(1234567.5, "CHF"), "1'234'567.50 CHF");
  assert.equal(formatMoney(null, "EUR"), "e panjohur");
  assert.equal(previousMonth("2027-01"), "2026-12");
});

test("an empty ledger shows unknown, not zero", () => {
  const r = report([]);
  for (const key of [
    "revenue",
    "gross_profit",
    "operating_profit",
    "cash_flow",
  ])
    assert.equal(value(r, key), null, key);
});

test("contribution margin and ROI", () => {
  const entry = (kind, category, amount) => ({
    id: category,
    kind,
    category,
    stage: "paid",
    amount,
    currency: "EUR",
    entry_date: "2026-03-01",
    paid_on: "2026-03-01",
    project_id: null,
    allocations: [],
  });
  const r = financeReport({
    entries: [
      entry("revenue", "project", 1000),
      entry("cost", "infrastructure", 200),
      entry("cost", "sales", 100),
      entry("cost", "administration", 200),
    ],
    rates: [],
    reporting: "EUR",
    year: 2026,
    today: "2026-12-10",
    balance: null,
  });
  assert.equal(value(r, "contribution_margin"), 0.7);
  assert.equal(value(r, "roi"), 1);
});

test("part payments count as cash on their own dates, once", () => {
  const invoice = e({
    kind: "revenue",
    category: "project",
    stage: "invoiced",
    amount: 10000,
    entry_date: "2026-01-05",
    payments: [{ amount: 4000, paid_on: "2026-02-10" }],
  });
  assert.deepEqual(cashMoves(invoice), [
    { amount: 4000, paid_on: "2026-02-10" },
  ]);
  // Marked paid later: only the remaining 6000 moves then.
  assert.deepEqual(
    cashMoves({ ...invoice, stage: "paid", paid_on: "2026-03-01" }),
    [
      { amount: 4000, paid_on: "2026-02-10" },
      { amount: 6000, paid_on: "2026-03-01" },
    ],
  );
});
