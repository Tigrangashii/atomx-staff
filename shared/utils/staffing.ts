/** Skills a project is missing, and what its people cost per month. */

export interface Staffer {
  id: string;
  name: string;
  projectIds: string[];
  skills: { name: string; level: number }[];
  allocations: {
    project_id: string;
    percent: number;
    starts_on: string;
    ends_on: string;
  }[];
}
export interface SkillNeed {
  project_id: string;
  skill: string;
  min_level: number;
}

const activeOn = (a: Staffer["allocations"][number], day: string) =>
  a.starts_on <= day && a.ends_on >= day;

/** Who on the project covers each need. An empty list is a gap. */
export function skillCoverage(
  needs: SkillNeed[],
  people: Staffer[],
  today: string,
) {
  return needs.map((need) => {
    const team = people.filter(
      (p) =>
        p.projectIds.includes(need.project_id) ||
        p.allocations.some(
          (a) => a.project_id === need.project_id && activeOn(a, today),
        ),
    );
    return {
      ...need,
      covered: team
        .filter((p) =>
          p.skills.some(
            (s) =>
              s.name.toLowerCase() === need.skill.toLowerCase() &&
              s.level >= need.min_level,
          ),
        )
        .map((p) => p.name),
    };
  });
}

/**
 * Monthly people cost per project from today's allocations. Currencies are not
 * mixed, and people without a recorded cost are named instead of counted as 0.
 */
export function projectPeopleCost(
  costs: { profile_id: string; monthly_cost: number; currency: string }[],
  people: Staffer[],
  today: string,
) {
  const rows = new Map<
    string,
    { totals: Record<string, number>; missing: string[] }
  >();
  for (const person of people) {
    const cost = costs.find((c) => c.profile_id === person.id);
    for (const a of person.allocations.filter((x) => activeOn(x, today))) {
      const row = rows.get(a.project_id) || { totals: {}, missing: [] };
      rows.set(a.project_id, row);
      if (!cost) {
        if (!row.missing.includes(person.name)) row.missing.push(person.name);
        continue;
      }
      const cents = Math.round(cost.monthly_cost * a.percent);
      row.totals[cost.currency] =
        Math.round((row.totals[cost.currency] || 0) * 100 + cents) / 100;
    }
  }
  return [...rows].map(([projectId, row]) => ({ projectId, ...row }));
}
