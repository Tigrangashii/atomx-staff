import { test } from "node:test";
import assert from "node:assert/strict";
import { analyzePlan, pastSlip, taskPace } from "../shared/utils/forecast.ts";

const m = (id, planned_date, dependsOn = [], extra = {}) => ({
  id,
  title: id,
  status: "planned",
  planned_date,
  actual_date: null,
  dependsOn,
  ...extra,
});
// design -> build -> launch, and a shorter side branch (docs) into launch
const plan = [
  m("design", "2027-01-10"),
  m("build", "2027-02-10", ["design"]),
  m("docs", "2027-01-20", ["design"]),
  m("launch", "2027-02-20", ["build", "docs"]),
];

test("the critical path is the chain with no spare time", () => {
  const a = analyzePlan(plan, "2027-01-01");
  assert.deepEqual(a.critical, ["design", "build", "launch"]);
  assert.equal(a.slack.docs, 21);
  assert.equal(a.slipDays, 0);
  assert.equal(a.forecastEnd, "2027-02-20");
});

test("a delay on the critical path moves the end by the same days", () => {
  const a = analyzePlan(plan, "2027-01-01", { id: "build", days: 7 });
  assert.equal(a.forecast.launch, "2027-02-27");
  assert.equal(a.slipDays, 7);
});

test("a delay inside the spare time moves nothing after it", () => {
  const a = analyzePlan(plan, "2027-01-01", { id: "docs", days: 14 });
  assert.equal(a.forecast.launch, "2027-02-20");
  assert.equal(a.slipDays, 0);
  const over = analyzePlan(plan, "2027-01-01", { id: "docs", days: 30 });
  assert.equal(over.slipDays, 9);
});

test("an overdue open item is expected today at the earliest", () => {
  const a = analyzePlan(plan, "2027-01-15");
  assert.equal(a.forecast.design, "2027-01-15");
  assert.equal(a.slipDays, 5);
});

test("a what-if delay adds to the delay that already exists", () => {
  const today = "2027-01-15";
  const before = analyzePlan(plan, today);
  const after = analyzePlan(plan, today, { id: "build", days: 7 });
  assert.equal(after.slipDays - before.slipDays, 7);
});

test("nothing is forecast without dates", () => {
  assert.equal(analyzePlan([m("x", null)], "2027-01-01"), null);
});

test("history needs three finished milestones", () => {
  const done = (id, planned, actual) =>
    m(id, planned, [], { status: "completed", actual_date: actual });
  const two = [
    done("a", "2027-01-01", "2027-01-03"),
    done("b", "2027-01-01", "2026-12-30"),
  ];
  assert.equal(pastSlip(two), null);
  assert.deepEqual(pastSlip([...two, done("c", "2027-01-01", "2027-01-11")]), {
    count: 3,
    typical: 2,
    worst: 10,
  });
});

test("task pace needs five finished tasks and never divides by one day", () => {
  const done = { status: "done", completed_at: "2027-01-31T10:00:00Z" };
  const open = { status: "backlog", completed_at: null };
  assert.equal(taskPace([done, open], "2027-02-01").perWeek, null);
  const pace = taskPace(
    [...Array(6).fill(done), ...Array(9).fill(open)],
    "2027-02-01",
  );
  assert.equal(pace.perWeek, 3);
  assert.equal(pace.weeksLeft, 3);
});
