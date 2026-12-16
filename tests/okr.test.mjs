import { test } from "node:test";
import assert from "node:assert/strict";
import {
  elapsedShare,
  formatMetric,
  keyResultProgress,
  latestVerified,
  objectiveHealth,
  objectiveProgress,
  formatDateSq,
  formatDateTimeSq,
} from "../shared/utils/okr.ts";

const m = (over) => ({
  id: "m",
  key_result_id: "k",
  value: 0,
  measured_on: "2026-01-01",
  evidence_note: "x",
  evidence_url: null,
  status: "verified",
  submitted_by: null,
  submitted_at: "2026-01-01T00:00:00Z",
  reviewed_by: null,
  reviewed_at: "2026-01-02T00:00:00Z",
  review_note: null,
  revision: 1,
  ...over,
});

test("only verified measurements count; latest by date then review time", () => {
  assert.equal(latestVerified([]), null);
  assert.equal(latestVerified([m({ status: "submitted" })]), null);
  const pick = latestVerified([
    m({ id: "old", measured_on: "2026-02-01", value: 10 }),
    m({ id: "rej", measured_on: "2026-05-01", status: "rejected" }),
    m({
      id: "a",
      measured_on: "2026-03-01",
      reviewed_at: "2026-03-02T00:00:00Z",
    }),
    m({
      id: "b",
      measured_on: "2026-03-01",
      reviewed_at: "2026-03-05T00:00:00Z",
    }),
  ]);
  assert.equal(pick.id, "b");
});

test("increase/decrease progress is linear from baseline to target and clamped", () => {
  const up = { direction: "increase", baseline: 0, target: 100 };
  assert.equal(keyResultProgress(up, 25), 0.25);
  assert.equal(keyResultProgress(up, -5), 0);
  assert.equal(keyResultProgress(up, 140), 1);
  const down = { direction: "decrease", baseline: 10, target: 5 }; // e.g. churn %
  assert.equal(keyResultProgress(down, 7.5), 0.5);
  assert.equal(keyResultProgress(down, 12), 0);
  // numeric strings from Postgres numeric are accepted
  assert.equal(
    keyResultProgress(
      { direction: "increase", baseline: "0", target: "9900" },
      "4950",
    ),
    0.5,
  );
});

test("threshold key results are binary", () => {
  assert.equal(
    keyResultProgress(
      { direction: "at_most", baseline: null, target: 200 },
      180,
    ),
    1,
  );
  assert.equal(
    keyResultProgress(
      { direction: "at_most", baseline: null, target: 200 },
      210,
    ),
    0,
  );
  assert.equal(
    keyResultProgress(
      { direction: "at_least", baseline: null, target: 40 },
      40,
    ),
    1,
  );
});

test("unknown stays unknown, never zero", () => {
  assert.equal(
    keyResultProgress({ direction: "increase", baseline: 0, target: 10 }, null),
    null,
  );
  assert.deepEqual(objectiveProgress([]), {
    progress: null,
    measured: 0,
    total: 0,
  });
  const r = objectiveProgress([
    { kr: { weight: 1, status: "active" }, progress: null },
    { kr: { weight: 1, status: "active" }, progress: null },
  ]);
  assert.equal(r.progress, null);
  assert.equal(r.total, 2);
});

test("objective progress is the weighted mean of measured active KRs with coverage", () => {
  const r = objectiveProgress([
    { kr: { weight: 3, status: "active" }, progress: 1 },
    { kr: { weight: 1, status: "active" }, progress: 0 },
    { kr: { weight: 5, status: "active" }, progress: null },
    { kr: { weight: 9, status: "cancelled" }, progress: 1 },
  ]);
  assert.equal(r.progress, 0.75);
  assert.equal(r.measured, 2);
  assert.equal(r.total, 3);
});

test("health compares progress to elapsed share of the period", () => {
  const half = elapsedShare("2026-01-01", "2026-01-10", "2026-01-05");
  assert.equal(half, 0.5);
  assert.equal(elapsedShare("2026-01-01", "2026-01-10", "2025-12-01"), 0);
  assert.equal(elapsedShare("2026-01-01", "2026-01-10", "2027-01-01"), 1);
  assert.equal(objectiveHealth(null, 0.5), "no_data");
  assert.equal(objectiveHealth(0.45, 0.5), "on_track");
  assert.equal(objectiveHealth(0.3, 0.5), "at_risk");
  assert.equal(objectiveHealth(0.1, 0.5), "off_track");
});

test("metric formatting keeps units and unknown as a dash", () => {
  assert.equal(
    formatMetric(null, { metric_kind: "number", unit: null, currency: null }),
    "—",
  );
  assert.match(
    formatMetric(9900, {
      metric_kind: "currency",
      unit: null,
      currency: "CHF",
    }),
    /CHF$/,
  );
  assert.match(
    formatMetric(12.5, { metric_kind: "percent", unit: null, currency: null }),
    /%$/,
  );
});

test("Albanian dates do not depend on browser locale data", () => {
  assert.equal(formatDateSq("2026-12-10"), "10 dhj 2026");
  assert.equal(formatDateSq(null), "—");
  assert.equal(formatDateTimeSq("2026-07-01T06:27:00Z"), "1 korr 2026, 08:27");
});
