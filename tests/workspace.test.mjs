import { test } from "node:test";
import assert from "node:assert/strict";
import { planTasks, reportDraft } from "../shared/utils/workspace.ts";

// 2026-12-10 is a Thursday; the week ends on Sunday the 13th.
const today = "2026-12-10";
let n = 0;
const t = (extra) => ({
  id: String(++n),
  number: n,
  title: `Detyra ${n}`,
  project_id: "p",
  priority: "medium",
  status: "ready",
  planned_start: null,
  due_date: null,
  blocked_reason: null,
  ...extra,
});
const ids = (list) => list.map((x) => x.id);

test("overdue, due today and started tasks are for today", () => {
  const overdue = t({ due_date: "2026-12-01" });
  const dueToday = t({ due_date: today });
  const started = t({ status: "in_progress", due_date: "2027-01-01" });
  const g = planTasks([overdue, dueToday, started], today);
  assert.equal(g.today.length, 3);
});

test("due by Sunday is this week, the rest is later", () => {
  const sunday = t({ due_date: "2026-12-13" });
  const monday = t({ due_date: "2026-12-14" });
  const undated = t({});
  const g = planTasks([sunday, monday, undated], today);
  assert.deepEqual(ids(g.week), [sunday.id]);
  assert.deepEqual(ids(g.later).sort(), ids([monday, undated]).sort());
});

test("finished and cancelled tasks are not planned", () => {
  const g = planTasks(
    [t({ status: "done" }), t({ status: "cancelled" })],
    today,
  );
  assert.equal(g.today.length + g.week.length + g.later.length, 0);
});

test("report draft uses only this project's recorded work", () => {
  const done = t({ status: "done", title: "Login" });
  const blocked = t({
    status: "in_progress",
    title: "Pagesat",
    blocked_reason: "Pritet banka",
  });
  const next = t({ title: "Profili" });
  const other = t({ project_id: "x", title: "Tjetër projekt" });
  const d = reportDraft({
    projectId: "p",
    projectName: "TEST",
    today,
    touched: [done, blocked, other],
    open: [blocked, next, other],
  });
  assert.match(d.todayWork, /Login/);
  assert.match(d.todayWork, /Pagesat/);
  assert.doesNotMatch(d.todayWork, /Tjetër/);
  assert.equal(d.completedTasks, `- #${done.number} Login`);
  assert.match(d.problems, /Pritet banka/);
  assert.equal(d.tomorrowPlan, `- #${next.number} Profili`);
  assert.equal(d.projectStatus, "blocked");
  assert.ok(!("hoursWorked" in d));
});
