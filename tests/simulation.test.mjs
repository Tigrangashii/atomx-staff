import { test } from "node:test";
import assert from "node:assert/strict";
import {
  applyVariant,
  DEFAULT_VARIANTS,
  EMPTY_ASSUMPTIONS,
  parseAssumptions,
  reversePlan,
  sensitivity,
  simulate,
} from "../shared/utils/simulation.ts";

const a = (extra = {}) => ({
  ...EMPTY_ASSUMPTIONS,
  price: 100,
  newPerMonth: 10,
  churn: 0,
  ...extra,
});

test("customers and revenue accumulate month by month", () => {
  const { months } = simulate(a(), 3);
  assert.deepEqual(
    months.map((m) => m.customers),
    [10, 20, 30],
  );
  assert.deepEqual(
    months.map((m) => m.revenue),
    [1000, 2000, 3000],
  );
});

test("churn removes existing customers", () => {
  const { months } = simulate(a({ startCustomers: 100, churn: 10 }), 1);
  assert.equal(months[0].customers, 100);
});

test("capacity and market size limit growth", () => {
  assert.equal(simulate(a({ maxNewPerMonth: 4 }), 3).summary.customers, 12);
  assert.equal(simulate(a({ marketSize: 25 }), 12).summary.customers, 25);
});

test("growth forces hiring, which costs money", () => {
  const run = simulate(a({ salary: 1000, customersPerEmployee: 10 }), 3);
  assert.deepEqual(
    run.months.map((m) => m.employees),
    [1, 2, 3],
  );
  assert.equal(run.months[2].costs, 3000);
});

test("break-even and capital needed", () => {
  const run = simulate(a({ otherFixed: 2500 }), 6);
  assert.equal(run.summary.breakEvenMonth, 3);
  assert.equal(run.summary.capitalNeeded, 2000);
  assert.equal(run.summary.cashOutMonth, 1);
  assert.equal(run.summary.sustainable, false);
});

test("a business that never earns has no break-even month", () => {
  assert.equal(
    simulate(a({ otherFixed: 1e6 }), 12).summary.breakEvenMonth,
    null,
  );
});

test("collection delay moves cash later, not profit", () => {
  const now = simulate(a(), 3);
  const late = simulate(a({ collectionDelay: 2 }), 3);
  assert.equal(late.summary.totalProfit, now.summary.totalProfit);
  assert.equal(late.months[0].cash, 0);
  assert.equal(late.summary.endCash, 1000);
});

test("investment arrives in its month", () => {
  const run = simulate(a({ investment: 5000, investmentMonth: 2 }), 2);
  assert.equal(run.months[1].cash, 1000 + 2000 + 5000);
});

test("conservative is worse than optimistic", () => {
  const base = a({ churn: 5, cac: 50, otherFixed: 500 });
  const profit = (v) => simulate(applyVariant(base, v), 24).summary.totalProfit;
  assert.ok(
    profit(DEFAULT_VARIANTS.conservative) < profit(DEFAULT_VARIANTS.optimistic),
  );
});

test("sensitivity ranks the biggest lever first", () => {
  const s = sensitivity(a({ otherFixed: 10, cac: 1 }), 12);
  assert.ok(["price", "newPerMonth"].includes(s[0].key));
  assert.ok(s[0].swing >= s.at(-1).swing);
});

test("reverse planning reaches the target", () => {
  const plan = reversePlan(a({ churn: 5, cac: 20 }), 1000, 12);
  const run = simulate(a({ churn: 5, newPerMonth: plan.newPerMonth }), 12);
  assert.ok(Math.abs(run.summary.customers - 1000) < 0.001);
  assert.ok(plan.marketingBudget > 0);
});

test("reverse planning says when the target is not feasible", () => {
  const plan = reversePlan(a({ maxNewPerMonth: 5, marketSize: 500 }), 1000, 12);
  assert.equal(plan.problems.length, 2);
});

test("assumptions are validated", () => {
  assert.ok("error" in parseAssumptions({ price: 10 }));
  assert.ok("error" in parseAssumptions(a({ churn: 150 })));
  assert.ok("error" in parseAssumptions(a({ price: -1 })));
  const ok = parseAssumptions({ price: 10, newPerMonth: 1, churn: 2 });
  assert.equal(ok.value.marketSize, null);
  assert.equal(ok.value.salary, 0);
});
