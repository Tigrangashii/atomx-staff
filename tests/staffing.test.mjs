import { test } from "node:test";
import assert from "node:assert/strict";
import { projectPeopleCost, skillCoverage } from "../shared/utils/staffing.ts";

const alloc = (project_id, percent, ends_on = "2027-12-31") => ({
  project_id,
  percent,
  starts_on: "2026-01-01",
  ends_on,
});
const people = [
  {
    id: "a",
    name: "Ana",
    projectIds: ["p"],
    skills: [{ name: "Vue", level: 4 }],
    allocations: [alloc("p", 50), alloc("q", 50)],
  },
  {
    id: "b",
    name: "Beni",
    projectIds: [],
    skills: [{ name: "devops", level: 2 }],
    allocations: [alloc("p", 20), alloc("q", 80, "2026-02-01")],
  },
];

test("a need is covered only by someone on the project at that level", () => {
  const [vue, devops, other] = skillCoverage(
    [
      { project_id: "p", skill: "vue", min_level: 3 },
      { project_id: "p", skill: "DevOps", min_level: 3 },
      { project_id: "z", skill: "Vue", min_level: 1 },
    ],
    people,
    "2026-12-11",
  );
  assert.deepEqual(vue.covered, ["Ana"]);
  assert.deepEqual(devops.covered, []);
  assert.deepEqual(other.covered, []);
});

test("cost follows today's allocation and names who has no cost", () => {
  const rows = projectPeopleCost(
    [{ profile_id: "a", monthly_cost: 2000.5, currency: "EUR" }],
    people,
    "2026-12-11",
  );
  const p = rows.find((r) => r.projectId === "p");
  assert.deepEqual(p.totals, { EUR: 1000.25 });
  assert.deepEqual(p.missing, ["Beni"]);
  // Beni's allocation to q has ended
  assert.deepEqual(rows.find((r) => r.projectId === "q").missing, []);
});
