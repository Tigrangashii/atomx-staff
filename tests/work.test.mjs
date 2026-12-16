import { test } from "node:test";
import assert from "node:assert/strict";
import {
  allowedMoves,
  BOARD_COLUMNS,
  isWorkOverdue,
  sortWork,
  WORK_STATUSES,
} from "../shared/utils/work.ts";

const engineering = [
  "backlog",
  "ready",
  "in_progress",
  "code_review",
  "qa",
  "approval",
  "ready_for_release",
  "deployed",
  "done",
];
const standard = ["backlog", "ready", "in_progress", "review", "done"];
const item = (status, extra = {}) => ({
  status,
  hasReviewer: false,
  blocked: false,
  ...extra,
});
const targets = (...args) => allowedMoves(...args).map((m) => m.status);

test("every workflow status has exactly one board column", () => {
  for (const status of Object.keys(WORK_STATUSES)) {
    if (status === "cancelled") continue;
    assert.equal(
      BOARD_COLUMNS.filter((c) => c.statuses.includes(status)).length,
      1,
      status,
    );
  }
});

test("only the next step forward is offered", () => {
  assert.deepEqual(targets(engineering, item("in_progress"), "assignee"), [
    "code_review",
    "ready",
  ]);
});

test("a blocked task cannot move forward", () => {
  assert.deepEqual(
    targets(standard, item("in_progress", { blocked: true }), "assignee"),
    ["ready"],
  );
});

test("the assignee cannot approve their own work when there is a reviewer", () => {
  const reviewed = item("review", { hasReviewer: true });
  assert.ok(!targets(standard, reviewed, "assignee").includes("done"));
  assert.ok(targets(standard, reviewed, "reviewer").includes("done"));
  assert.ok(targets(standard, item("review"), "assignee").includes("done"));
});

test("only the Director cancels and restores", () => {
  assert.ok(targets(standard, item("ready"), "director").includes("cancelled"));
  assert.ok(
    !targets(standard, item("ready"), "assignee").includes("cancelled"),
  );
  assert.deepEqual(targets(standard, item("cancelled"), "assignee"), []);
  assert.deepEqual(targets(standard, item("cancelled"), "director"), [
    "backlog",
  ]);
});

test("a plain member gets no moves", () => {
  assert.deepEqual(targets(standard, item("ready"), "member"), []);
});

test("overdue work sorts first, then priority", () => {
  const w = (number, priority, due_date, status = "ready") => ({
    number,
    priority,
    due_date,
    status,
  });
  const today = "2026-12-10";
  assert.equal(isWorkOverdue(w(1, "low", "2026-12-09"), today), true);
  assert.equal(isWorkOverdue(w(1, "low", "2026-12-09", "done"), today), false);
  const sorted = sortWork(
    [
      w(1, "urgent", null),
      w(2, "low", "2026-12-01"),
      w(3, "high", "2027-01-01"),
    ],
    today,
  );
  assert.deepEqual(
    sorted.map((s) => s.number),
    [2, 1, 3],
  );
});
