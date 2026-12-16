import { test } from "node:test";
import assert from "node:assert/strict";
import {
  isPhaseOverdue,
  PHASE_STATUSES,
  PHASE_TRANSITIONS,
  phaseNeedsReason,
} from "../shared/utils/lifecycle.ts";
import { PROJECT_TYPE_KEYS } from "../shared/utils/project-types.ts";

test("there are exactly seven project types", () => {
  assert.equal(PROJECT_TYPE_KEYS.length, 7);
});

test("every status has transitions only to known statuses", () => {
  for (const [from, targets] of Object.entries(PHASE_TRANSITIONS)) {
    assert.ok(from in PHASE_STATUSES);
    for (const to of targets) assert.ok(to in PHASE_STATUSES);
  }
});

test("a phase cannot jump straight to completed", () => {
  assert.ok(!PHASE_TRANSITIONS.not_started.includes("completed"));
});

test("pausing, skipping and reopening need a reason", () => {
  assert.equal(phaseNeedsReason("in_progress", "paused"), true);
  assert.equal(phaseNeedsReason("not_started", "skipped"), true);
  assert.equal(phaseNeedsReason("completed", "in_progress"), true);
  assert.equal(phaseNeedsReason("not_started", "in_progress"), false);
  assert.equal(phaseNeedsReason("in_progress", "completed"), false);
});

test("overdue only for unfinished phases with a past planned end", () => {
  const today = "2026-12-10";
  const p = (status, planned_end) =>
    isPhaseOverdue({ status, planned_end }, today);
  assert.equal(p("in_progress", "2026-12-09"), true);
  assert.equal(p("in_progress", "2026-12-10"), false);
  assert.equal(p("completed", "2026-01-01"), false);
  assert.equal(p("not_started", null), false);
});
