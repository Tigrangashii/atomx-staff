import { test } from "node:test";
import assert from "node:assert/strict";
import {
  priorities,
  projectHealth,
  riskLevel,
} from "../shared/utils/management.ts";

test("risk severity is probability times impact", () => {
  assert.deepEqual(riskLevel(5, 4), { score: 20, level: "critical" });
  assert.equal(riskLevel(3, 5).level, "critical");
  assert.equal(riskLevel(2, 4).level, "medium");
  assert.equal(riskLevel(1, 5).level, "low");
});

const calm = {
  overdueMilestones: 0,
  blockedTasks: 0,
  overdueTasks: 0,
  criticalRisks: 0,
  budgetShare: null,
};

test("project health explains itself", () => {
  assert.deepEqual(projectHealth(calm), { health: "good", reasons: [] });
  assert.equal(projectHealth({ ...calm, blockedTasks: 1 }).health, "attention");
  const bad = projectHealth({
    ...calm,
    overdueMilestones: 1,
    budgetShare: 1.2,
  });
  assert.equal(bad.health, "risk");
  assert.equal(bad.reasons.length, 2);
});

const nothing = {
  criticalRisks: [],
  overdueMilestones: [],
  blockedTasks: [],
  pendingDecisions: 0,
  pendingMeasurements: 0,
  reviews: 0,
  offTrackObjectives: [],
  runwayMonths: null,
  overloaded: [],
};

test("nothing wrong means an empty priority list", () => {
  assert.deepEqual(priorities(nothing), []);
  assert.deepEqual(priorities({ ...nothing, runwayMonths: 17 }), []);
});

test("money and critical risks come before approvals", () => {
  const list = priorities({
    ...nothing,
    pendingDecisions: 2,
    criticalRisks: [{ title: "Serveri", owner: "Tigran" }],
    runwayMonths: 3,
  });
  assert.deepEqual(
    list.map((p) => p.rank),
    [1, 2, 5],
  );
});

test("a risk past its review date is escalated before approvals", () => {
  const list = priorities({
    ...nothing,
    pendingDecisions: 1,
    overdueReviews: [{ title: "Serveri", owner: "Tigran", days: 3 }],
  });
  assert.match(list[0].title, /pa u rishikuar: Serveri/);
  assert.match(list[0].detail, /3 ditë/);
  assert.equal(list.length, 2);
});
