import { test } from "node:test";
import assert from "node:assert/strict";
import {
  dueDuringLeave,
  mondayOf,
  personLoad,
  singlePersonProjects,
} from "../shared/utils/capacity.ts";

// 2026-12-07 is a Monday.
const base = {
  today: "2026-12-07",
  weeks: 2,
  schedule: { weekly_hours: 40, work_days: [1, 2, 3, 4, 5] },
  holidays: [],
  leaves: [],
  allocations: [],
  tasks: [],
};
const task = (extra) => ({
  id: "t",
  remaining_hours: null,
  estimated_hours: null,
  planned_start: null,
  due_date: null,
  ...extra,
});

test("weeks start on Monday", () => {
  assert.equal(mondayOf("2026-12-13"), "2026-12-07");
  assert.equal(mondayOf("2026-12-14"), "2026-12-14");
});

test("holidays and approved leave reduce capacity", () => {
  const r = personLoad({
    ...base,
    holidays: ["2026-12-08"],
    leaves: [{ start: "2026-12-10", end: "2026-12-11" }],
  });
  assert.equal(r.weeks[0].availableHours, 16);
  assert.equal(r.weeks[0].leaveDays, 2);
  assert.equal(r.weeks[1].availableHours, 40);
});

test("a holiday inside leave is not counted twice", () => {
  const r = personLoad({
    ...base,
    holidays: ["2026-12-08"],
    leaves: [{ start: "2026-12-07", end: "2026-12-13" }],
  });
  assert.equal(r.weeks[0].availableHours, 0);
  assert.equal(r.weeks[0].leaveDays, 4);
  assert.equal(r.weeks[0].state, "away");
});

test("without a schedule capacity is unknown, never assumed", () => {
  const r = personLoad({ ...base, schedule: null });
  assert.equal(r.weeks[0].availableHours, null);
  assert.equal(r.weeks[0].state, "unknown");
});

test("task hours spread over available days until the due date", () => {
  const r = personLoad({
    ...base,
    tasks: [task({ remaining_hours: 20, due_date: "2026-12-18" })],
  });
  assert.equal(r.weeks[0].plannedHours, 10);
  assert.equal(r.weeks[1].plannedHours, 10);
});

test("overdue work lands in the current week", () => {
  const r = personLoad({
    ...base,
    tasks: [task({ estimated_hours: 50, due_date: "2026-12-01" })],
  });
  assert.equal(r.weeks[0].plannedHours, 50);
  assert.equal(r.weeks[0].state, "over");
});

test("tasks without hours or dates are reported, not invented", () => {
  const r = personLoad({
    ...base,
    tasks: [task({ due_date: "2026-12-11" }), task({ remaining_hours: 6 })],
  });
  assert.equal(r.unestimated, 1);
  assert.equal(r.unscheduledHours, 6);
  assert.equal(r.undated, 1);
  assert.equal(r.weeks[0].plannedHours, 0);
});

test("allocations above 100% mean overloaded", () => {
  const a = (percent) => ({
    percent,
    starts_on: "2026-12-01",
    ends_on: "2026-12-13",
  });
  const r = personLoad({ ...base, allocations: [a(80), a(40)] });
  assert.equal(r.weeks[0].allocationPercent, 120);
  assert.equal(r.weeks[0].state, "over");
  assert.equal(r.weeks[1].state, "under");
});

test("tasks due during leave are conflicts", () => {
  const found = dueDuringLeave(
    [{ due_date: "2026-12-10" }, { due_date: "2026-12-20" }],
    [{ start: "2026-12-09", end: "2026-12-11" }],
  );
  assert.equal(found.length, 1);
});

test("single person dependency needs at least two tasks", () => {
  const t = (project_id, assignee_id) => ({ project_id, assignee_id });
  assert.deepEqual(
    singlePersonProjects([
      t("a", "x"),
      t("a", "x"),
      t("b", "x"),
      t("c", "x"),
      t("c", "y"),
    ]),
    [{ projectId: "a", profileId: "x", tasks: 2 }],
  );
});

test("a task waiting for review is not counted as the assignee's work", () => {
  const r = personLoad({
    ...base,
    tasks: [
      task({ remaining_hours: 20, due_date: "2026-12-18", status: "review" }),
      task({ status: "review" }),
      task({ remaining_hours: 10, due_date: "2026-12-18", status: "backlog" }),
    ],
  });
  assert.equal(r.weeks[0].plannedHours + r.weeks[1].plannedHours, 10);
  assert.equal(r.unestimated, 0);
});
