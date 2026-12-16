// Regression tests for existing deterministic business rules (Phase A baseline).
// Node 24 strips TypeScript types natively, so shared utils are imported directly.
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  isProgressMonth,
  isProgressPercentage,
  progressMonthLabel,
  projectProgressSeries,
} from "../shared/utils/project-progress.ts";
import {
  annualLeaveBalance,
  disciplinaryPeriodDays,
  isDisciplinaryDeductionDays,
} from "../shared/utils/disciplinary-leave.ts";

test("progress month accepts YYYY-MM only", () => {
  assert.equal(isProgressMonth("2026-12"), true);
  for (const bad of ["2026-13", "2026-1", "0000-01", "26-12", 202612, null])
    assert.equal(isProgressMonth(bad), false, String(bad));
});

test("progress percentage is 0–100 with at most two decimals", () => {
  for (const ok of [0, 55.25, 100])
    assert.equal(isProgressPercentage(ok), true);
  for (const bad of [-1, 100.01, 12.345, Number.NaN, "50", null])
    assert.equal(isProgressPercentage(bad), false, String(bad));
});

test("progress series keeps missing months unknown, not zero", () => {
  const series = projectProgressSeries(
    {
      "2026-03": {
        percentage: 40,
        reported_by: "x",
        reported_name: "HR",
        reported_at: "2026-03-31T10:00:00Z",
        revision: 1,
        history: [],
      },
    },
    "2026",
  );
  assert.equal(series.length, 12);
  assert.equal(series[2].percentage, 40);
  assert.equal(series[0].percentage, null);
  assert.equal(progressMonthLabel("2026-12"), "Dhjetor 2026");
});

test("suspension days count inclusive weekdays only", () => {
  // Fri 2026-12-04 .. Mon 2026-12-07 => Fri + Mon
  assert.equal(disciplinaryPeriodDays("2026-12-04", "2026-12-07"), 2);
  assert.equal(disciplinaryPeriodDays("2026-12-05", "2026-12-06"), 0);
  assert.equal(disciplinaryPeriodDays("2026-12-07", "2026-12-04"), null);
  assert.equal(disciplinaryPeriodDays("2026-02-30", "2026-03-02"), null);
});

test("leave balance subtracts deductions and reports compensation", () => {
  assert.deepEqual(annualLeaveBalance(20, 5, 3), {
    remaining: 12,
    compensationDays: 0,
  });
  assert.deepEqual(annualLeaveBalance(20, 18, 4), {
    remaining: -2,
    compensationDays: 2,
  });
  assert.equal(isDisciplinaryDeductionDays(2.5), false);
  assert.equal(isDisciplinaryDeductionDays(undefined), true);
});
