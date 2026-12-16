import { test } from "node:test";
import assert from "node:assert/strict";
import { contractSummary } from "../shared/utils/contract.ts";

const entry = (extra) => ({
  id: "e",
  kind: "revenue",
  category: "project",
  stage: "invoiced",
  amount: 1000,
  currency: "EUR",
  entry_date: "2026-11-01",
  paid_on: null,
  project_id: "p",
  allocations: [],
  ...extra,
});
const base = {
  projectId: "p",
  contract: {
    contract_value: 10000,
    currency: "EUR",
    estimated_hours: 100,
    estimated_cost: 6000,
  },
  changes: [
    { amount: 500, extra_hours: 8, status: "approved" },
    { amount: 900, extra_hours: 20, status: "proposed" },
    { amount: 700, extra_hours: 5, status: "rejected" },
  ],
  rates: [],
  taskHours: [3, null, 4.5],
};

test("only approved changes raise the contract", () => {
  const s = contractSummary({ ...base, entries: [] });
  assert.equal(s.contracted, 10500);
  assert.equal(s.pendingChanges, 900);
  assert.equal(s.estimatedHours, 108);
  assert.equal(s.actualHours, 7.5);
  assert.equal(s.expectedProfit, 4500);
});

test("earned, invoiced and collected stay apart", () => {
  const s = contractSummary({
    ...base,
    entries: [
      entry({ stage: "accrued", amount: 300 }),
      entry({ stage: "invoiced", amount: 2000 }),
      entry({ stage: "paid", amount: 4000, paid_on: "2026-11-20" }),
      entry({ stage: "planned", amount: 9999 }),
      entry({ stage: "void", amount: 9999 }),
      entry({ project_id: "other", amount: 9999 }),
    ],
  });
  assert.equal(s.recognised, 6300);
  assert.equal(s.invoiced, 6000);
  assert.equal(s.collected, 4000);
  assert.equal(s.outstanding, 2000);
  assert.equal(s.toInvoice, 4500);
});

test("a shared cost counts only with this project's share", () => {
  const s = contractSummary({
    ...base,
    entries: [
      entry({
        kind: "cost",
        category: "software",
        stage: "paid",
        amount: 200,
        project_id: null,
        allocations: [
          { project_id: "p", percent: 25 },
          { project_id: "other", percent: 75 },
        ],
      }),
    ],
  });
  assert.equal(s.actualCosts, 50);
  assert.equal(s.profitToDate, -50);
});

test("a missing exchange rate makes totals unknown, not smaller", () => {
  const s = contractSummary({ ...base, entries: [entry({ currency: "CHF" })] });
  assert.equal(s.missingRates, 1);
  assert.equal(s.invoiced, null);
  assert.equal(s.contracted, 10500);
});
