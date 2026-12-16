import { test } from "node:test";
import assert from "node:assert/strict";
import { pipelineSummary, salesMetrics } from "../shared/utils/commercial.ts";

const sub = (customer_id, price, started_on, ended_on = null) => ({
  customer_id,
  price_monthly: price,
  currency: "EUR",
  started_on,
  ended_on,
});
const run = (extra = {}) =>
  salesMetrics({
    subscriptions: [],
    customers: [],
    campaigns: [],
    rates: [],
    reporting: "EUR",
    today: "2026-12-10",
    ...extra,
  });
const value = (list, key) => list.find((m) => m.key === key).value;

test("no data means unknown, not zero", () => {
  for (const m of run()) {
    assert.equal(m.value, null, m.key);
    assert.ok(m.missing);
  }
});

test("MRR counts only active subscriptions", () => {
  const r = run({
    subscriptions: [
      sub("a", 29, "2026-01-01"),
      sub("b", 59, "2026-01-01", "2026-12-01"),
      sub("c", 29, "2027-01-01"),
    ],
  });
  assert.equal(value(r, "mrr"), 29);
  assert.equal(value(r, "customers"), 1);
});

test("churn is measured over the last full month", () => {
  const r = run({
    subscriptions: [
      sub("a", 10, "2026-01-01"),
      sub("b", 10, "2026-01-01"),
      sub("c", 10, "2026-01-01"),
      sub("d", 10, "2026-01-01", "2026-11-15"),
    ],
  });
  assert.equal(value(r, "churn"), 0.25);
  assert.equal(value(r, "ltv"), 40);
});

test("CAC divides campaign spend by customers it brought", () => {
  const r = run({
    campaigns: [
      { id: "x", spend: 300, currency: "EUR", starts_on: "2026-11-01" },
    ],
    customers: [
      { id: "1", since: "2026-11-10", campaign_id: "x" },
      { id: "2", since: "2026-11-20", campaign_id: "x" },
      { id: "3", since: "2026-11-20", campaign_id: null },
    ],
  });
  assert.equal(value(r, "cac"), 150);
});

test("zero churn gives no lifetime value instead of infinity", () => {
  const r = run({ subscriptions: [sub("a", 10, "2026-01-01")] });
  assert.equal(value(r, "churn"), 0);
  assert.equal(value(r, "ltv"), null);
});

test("win rate looks only at closed leads", () => {
  const lead = (stage) => ({ stage, value_monthly: null });
  const s = pipelineSummary([
    lead("new"),
    lead("won"),
    lead("lost"),
    lead("lost"),
    lead("lost"),
  ]);
  assert.equal(s.winRate, 0.25);
  assert.equal(s.open, 1);
  assert.equal(pipelineSummary([lead("new")]).winRate, null);
});

test("revenue churn, retention and CAC payback", () => {
  const sub = (customer_id, price_monthly, ended_on = null) => ({
    customer_id,
    price_monthly,
    currency: "EUR",
    started_on: "2026-01-01",
    ended_on,
  });
  const result = salesMetrics({
    today: "2026-12-10",
    reporting: "EUR",
    rates: [],
    subscriptions: [
      sub("a", 100),
      sub("b", 50, "2026-11-15"),
      sub("c", 50),
      // "c" buys a second subscription during November
      { ...sub("c", 30), started_on: "2026-11-10" },
    ],
    customers: [{ id: "a", since: "2026-11-01", campaign_id: "k" }],
    campaigns: [
      { id: "k", spend: 300, currency: "EUR", starts_on: "2026-10-01" },
    ],
  });
  const value = (key) => result.find((m) => m.key === key).value;
  assert.equal(value("revenue_churn"), 0.25);
  assert.equal(value("nrr"), 0.9);
  assert.equal(value("cac_payback"), 3.3);
});

test("retention is unknown without customers at the start", () => {
  const result = salesMetrics({
    today: "2026-12-10",
    reporting: "EUR",
    rates: [],
    subscriptions: [],
    customers: [],
    campaigns: [],
  });
  for (const key of ["revenue_churn", "nrr", "cac_payback"])
    assert.equal(result.find((m) => m.key === key).value, null);
});
