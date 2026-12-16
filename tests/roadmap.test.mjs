import { test } from "node:test";
import assert from "node:assert/strict";
import {
  baselineDrift,
  daysBetween,
  periodKey,
  periodLabel,
  roadmapOutlook,
  timelineScale,
} from "../shared/utils/roadmap.ts";

const today = "2026-12-10";
const item = (id, planned_date, dependsOn = [], status = "planned") => ({
  id,
  title: id,
  status,
  planned_date,
  actual_date: status === "completed" ? planned_date : null,
  dependsOn,
});

test("days between dates", () => {
  assert.equal(daysBetween("2026-12-31", "2027-01-02"), 2);
});

test("an overdue milestone pushes everything that depends on it", () => {
  const o = roadmapOutlook(
    [
      item("a", "2026-12-01"),
      item("b", "2026-12-05", ["a"]),
      item("c", "2027-01-01", ["b"]),
    ],
    today,
  );
  assert.equal(o.get("a").overdue, true);
  assert.equal(o.get("a").slipDays, 9);
  assert.equal(o.get("b").notBefore, today);
  assert.deepEqual(o.get("b").blockedBy, ["a"]);
  // c is far enough in the future to absorb the delay
  assert.equal(o.get("c").slipDays, 0);
});

test("a dependency planned later than its dependant is a conflict", () => {
  const o = roadmapOutlook(
    [item("late", "2027-03-01"), item("early", "2027-02-01", ["late"])],
    today,
  );
  assert.equal(o.get("early").notBefore, "2027-03-01");
  assert.equal(o.get("early").slipDays, 28);
});

test("completed and cancelled dependencies do not block", () => {
  const o = roadmapOutlook(
    [
      item("done", "2026-12-01", [], "completed"),
      item("dropped", "2027-05-01", [], "cancelled"),
      item("next", "2027-01-01", ["done", "dropped"]),
    ],
    today,
  );
  assert.deepEqual(o.get("next").blockedBy, []);
  assert.equal(o.get("next").slipDays, 0);
});

test("no date means no invented date", () => {
  const o = roadmapOutlook([item("x", null)], today);
  assert.equal(o.get("x").notBefore, null);
  assert.equal(o.get("x").overdue, false);
});

test("drift is measured against the approved baseline", () => {
  const snap = [{ id: "a", planned_date: "2027-01-01" }];
  assert.equal(
    baselineDrift({ id: "a", planned_date: "2027-01-15" }, snap),
    14,
  );
  assert.equal(
    baselineDrift({ id: "z", planned_date: "2027-01-15" }, snap),
    "new",
  );
  assert.equal(baselineDrift({ id: "a", planned_date: null }, snap), null);
});

test("period grouping and labels", () => {
  assert.equal(periodKey("2027-04-01", "quarter"), "2027-Q2");
  assert.equal(periodKey("2027-04-01", "month"), "2027-04");
  assert.equal(periodLabel("2027-Q2"), "Prill – Qershor 2027");
  assert.equal(periodLabel("2026-Q4"), "Tetor – Dhjetor 2026");
  assert.equal(periodLabel("2027-Q1"), "Janar – Mars 2027");
  assert.equal(periodLabel("2027-04"), "Prill 2027");
});

test("timeline covers whole months", () => {
  const s = timelineScale(["2026-12-15", "2027-02-01"]);
  assert.deepEqual(
    s.months.map((m) => m.key),
    ["2026-12", "2027-01", "2027-02"],
  );
  assert.equal(s.position("2026-12-01"), 0);
  assert.ok(s.position("2027-02-01") < 100);
  assert.equal(timelineScale([]), null);
});
