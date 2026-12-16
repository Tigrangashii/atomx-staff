/**
 * Critical path and forecast from milestone dates and dependencies.
 *
 * One assumption: each step needs as long as the plan gives it after the latest
 * thing it depends on. So when a dependency slips, what follows slips with it
 * unless there was spare time.
 */
import { daysBetween, type RoadmapItem } from "./roadmap.ts";

const addDays = (date: string, days: number) =>
  new Date(Date.parse(`${date}T00:00:00Z`) + days * 86_400_000)
    .toISOString()
    .slice(0, 10);
const latestOf = (dates: string[]) => dates.reduce((a, b) => (a > b ? a : b));

export interface PlanAnalysis {
  /** Last planned date, and where it lands with today's delays. */
  plannedEnd: string;
  forecastEnd: string;
  slipDays: number;
  /** Open items that move the end date if they slip by even one day. */
  critical: string[];
  /** Days each open item can slip without moving the planned end. */
  slack: Record<string, number>;
  forecast: Record<string, string>;
}

/** null when no milestone has a date: there is nothing to compute from. */
export function analyzePlan(
  items: RoadmapItem[],
  today: string,
  delay?: { id: string; days: number },
): PlanAnalysis | null {
  const dated = items.filter(
    (i) => i.status !== "cancelled" && i.planned_date !== null,
  );
  if (!dated.length) return null;
  const byId = new Map(dated.map((i) => [i.id, i]));
  const open = (i: RoadmapItem) => i.status !== "completed";
  const parents = (i: RoadmapItem) =>
    i.dependsOn.map((id) => byId.get(id)).filter((p) => p !== undefined);
  /** Time the plan leaves between an item and the latest thing before it. */
  const gap = (i: RoadmapItem) => {
    const before = parents(i).map((p) => p.planned_date!);
    return before.length
      ? Math.max(0, daysBetween(latestOf(before), i.planned_date!))
      : 0;
  };

  const forecast: Record<string, string> = {};
  const visiting = new Set<string>();
  function expected(i: RoadmapItem): string {
    const known = forecast[i.id];
    if (known) return known;
    if (!open(i)) return (forecast[i.id] = i.actual_date || i.planned_date!);
    let date = i.planned_date!;
    // Something still open cannot be finished in the past.
    if (date < today) date = today;
    // The database forbids cycles; this only protects against bad input.
    if (!visiting.has(i.id)) {
      visiting.add(i.id);
      for (const p of parents(i).filter(open))
        date = latestOf([date, addDays(expected(p), gap(i))]);
      visiting.delete(i.id);
    }
    // A "what if" delay comes on top of what is already expected.
    if (delay?.id === i.id) date = addDays(date, delay.days);
    return (forecast[i.id] = date);
  }
  dated.forEach(expected);

  const plannedEnd = latestOf(dated.map((i) => i.planned_date!));
  const latestAllowed: Record<string, string> = {};
  function allowed(i: RoadmapItem, seen: Set<string>): string {
    const known = latestAllowed[i.id];
    if (known) return known;
    seen.add(i.id);
    const next = dated.filter(
      (c) => open(c) && c.dependsOn.includes(i.id) && !seen.has(c.id),
    );
    const date = next.length
      ? next
          .map((c) => addDays(allowed(c, seen), -gap(c)))
          .reduce((a, b) => (a < b ? a : b))
      : plannedEnd;
    seen.delete(i.id);
    return (latestAllowed[i.id] = date);
  }
  const slack: Record<string, number> = {};
  for (const i of dated.filter(open))
    slack[i.id] = Math.max(
      0,
      daysBetween(i.planned_date!, allowed(i, new Set())),
    );

  const forecastEnd = latestOf(Object.values(forecast));
  return {
    plannedEnd,
    forecastEnd,
    slipDays: Math.max(0, daysBetween(plannedEnd, forecastEnd)),
    critical: dated
      .filter((i) => open(i) && slack[i.id] === 0)
      .sort((a, b) => a.planned_date!.localeCompare(b.planned_date!))
      .map((i) => i.id),
    slack,
    forecast,
  };
}

export const MIN_PAST_MILESTONES = 3;
/** How late finished milestones were; null with too little history. */
export function pastSlip(items: RoadmapItem[]) {
  const late = items
    .filter((i) => i.status === "completed" && i.planned_date && i.actual_date)
    .map((i) => Math.max(0, daysBetween(i.planned_date!, i.actual_date!)))
    .sort((a, b) => a - b);
  if (late.length < MIN_PAST_MILESTONES) return null;
  const mid = Math.floor(late.length / 2);
  return {
    count: late.length,
    typical: Math.round(
      late.length % 2 ? late[mid]! : (late[mid - 1]! + late[mid]!) / 2,
    ),
    worst: late.at(-1)!,
  };
}

export const MIN_DONE_TASKS = 5;
/** Tasks finished per week over the last 8 weeks, and weeks left at that pace. */
export function taskPace(
  tasks: { status: string; completed_at: string | null }[],
  today: string,
) {
  const open = tasks.filter(
    (t) => t.status !== "done" && t.status !== "cancelled",
  ).length;
  const recent = tasks
    .filter((t) => t.status === "done" && t.completed_at)
    .map((t) => t.completed_at!.slice(0, 10))
    .filter((d) => {
      const age = daysBetween(d, today);
      return age >= 0 && age <= 56;
    })
    .sort();
  if (recent.length < MIN_DONE_TASKS)
    return { open, done: recent.length, perWeek: null, weeksLeft: null };
  // A burst on one day is not a weekly rate: count at least two weeks.
  const weeks = Math.max(14, daysBetween(recent[0]!, today)) / 7;
  const perWeek = recent.length / weeks;
  return {
    open,
    done: recent.length,
    perWeek: Math.round(perWeek * 10) / 10,
    weeksLeft: Math.ceil(open / perWeek),
  };
}
