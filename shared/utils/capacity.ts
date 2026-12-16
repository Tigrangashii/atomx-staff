/**
 * Weekly capacity. Unknown stays unknown: a person without a schedule has no
 * capacity figure, and a task without hours is counted, never guessed.
 */
export interface Schedule {
  weekly_hours: number;
  /** ISO weekdays, 1 = Monday. */
  work_days: number[];
}
export interface DateRange {
  start: string;
  end: string;
}
export interface Allocation {
  percent: number;
  starts_on: string;
  ends_on: string;
}
export interface LoadTask {
  id: string;
  remaining_hours: number | null;
  estimated_hours: number | null;
  planned_start: string | null;
  due_date: string | null;
  status?: string;
}
export type LoadState = "unknown" | "away" | "over" | "ok" | "under";

export interface WeekLoad {
  weekStart: string;
  availableHours: number | null;
  leaveDays: number;
  plannedHours: number;
  allocationPercent: number;
  state: LoadState;
}
export interface PersonLoad {
  weeks: WeekLoad[];
  /** Open tasks with neither remaining nor estimated hours. */
  unestimated: number;
  /** How many tasks with hours have no due date. */
  undated: number;
  /** Hours of tasks without a due date: real work that cannot be placed. */
  unscheduledHours: number;
}

const DAY = 86_400_000;
const toTime = (date: string) => Date.parse(`${date}T00:00:00Z`);
const toDate = (time: number) => new Date(time).toISOString().slice(0, 10);
export const addDays = (date: string, days: number) =>
  toDate(toTime(date) + days * DAY);
const isoWeekday = (date: string) => new Date(toTime(date)).getUTCDay() || 7;
export const mondayOf = (date: string) => addDays(date, 1 - isoWeekday(date));
const inRange = (date: string, range: DateRange) =>
  date >= range.start && date <= range.end;

function datesBetween(start: string, end: string, limit = 730): string[] {
  const dates: string[] = [];
  for (let d = start; d <= end && dates.length < limit; d = addDays(d, 1))
    dates.push(d);
  return dates;
}

export function personLoad(input: {
  today: string;
  weeks: number;
  schedule: Schedule | null;
  holidays: string[];
  leaves: DateRange[];
  allocations: Allocation[];
  tasks: LoadTask[];
}): PersonLoad {
  const { today, schedule } = input;
  const holidays = new Set(input.holidays);
  const first = mondayOf(today);
  const onLeave = (d: string) => input.leaves.some((l) => inRange(d, l));
  const isScheduled = (d: string) =>
    (schedule?.work_days || [1, 2, 3, 4, 5]).includes(isoWeekday(d)) &&
    !holidays.has(d);
  const isAvailable = (d: string) => isScheduled(d) && !onLeave(d);

  const hoursByDay = new Map<string, number>();
  let unestimated = 0;
  let undated = 0;
  let unscheduledHours = 0;
  for (const task of input.tasks) {
    // Waiting for someone to check it: the assignee's work is done.
    if (task.status === "review") continue;
    const hours = task.remaining_hours ?? task.estimated_hours;
    if (hours === null) {
      unestimated++;
      continue;
    }
    if (hours <= 0) continue;
    if (!task.due_date) {
      undated++;
      unscheduledHours += hours;
      continue;
    }
    // Overdue work is due now. Otherwise spread it over the days still left.
    let days: string[];
    if (task.due_date < today) days = [today];
    else {
      const start =
        task.planned_start && task.planned_start > today
          ? task.planned_start
          : today;
      days = datesBetween(
        start > task.due_date ? task.due_date : start,
        task.due_date,
      ).filter(isAvailable);
      if (!days.length) days = [task.due_date];
    }
    for (const d of days)
      hoursByDay.set(d, (hoursByDay.get(d) || 0) + hours / days.length);
  }

  const weeks: WeekLoad[] = [];
  for (let w = 0; w < input.weeks; w++) {
    const weekStart = addDays(first, w * 7);
    const dates = datesBetween(weekStart, addDays(weekStart, 6));
    const scheduled = dates.filter(isScheduled);
    const available = scheduled.filter((d) => !onLeave(d));
    const availableHours = schedule
      ? (schedule.weekly_hours / schedule.work_days.length) * available.length
      : null;
    const plannedHours = dates.reduce(
      (sum, d) => sum + (hoursByDay.get(d) || 0),
      0,
    );
    const allocationPercent = scheduled.length
      ? scheduled.reduce(
          (sum, d) =>
            sum +
            input.allocations
              .filter((a) => d >= a.starts_on && d <= a.ends_on)
              .reduce((s, a) => s + a.percent, 0),
          0,
        ) / scheduled.length
      : 0;
    weeks.push({
      weekStart,
      availableHours: availableHours === null ? null : round(availableHours),
      leaveDays: scheduled.length - available.length,
      plannedHours: round(plannedHours),
      allocationPercent: Math.round(allocationPercent),
      state: loadState(availableHours, plannedHours, allocationPercent),
    });
  }
  return {
    weeks,
    unestimated,
    undated,
    unscheduledHours: round(unscheduledHours),
  };
}

const round = (n: number) => Math.round(n * 10) / 10;

export function loadState(
  availableHours: number | null,
  plannedHours: number,
  allocationPercent: number,
): LoadState {
  if (availableHours === null) return "unknown";
  if (availableHours === 0) return plannedHours > 0.05 ? "over" : "away";
  const load = Math.max(plannedHours / availableHours, allocationPercent / 100);
  if (load > 1.0001) return "over";
  return load < 0.5 ? "under" : "ok";
}

export const LOAD_LABELS: Record<LoadState, string> = {
  unknown: "Pa orar",
  away: "Mungon",
  over: "Mbingarkuar",
  ok: "Në rregull",
  under: "Nën kapacitet",
};

/** Open tasks whose due date falls inside the assignee's approved leave. */
export function dueDuringLeave<T extends { due_date: string | null }>(
  tasks: T[],
  leaves: DateRange[],
): T[] {
  return tasks.filter(
    (t) => t.due_date !== null && leaves.some((l) => inRange(t.due_date!, l)),
  );
}

/** Projects where two or more open tasks all depend on the same one person. */
export function singlePersonProjects(
  tasks: { project_id: string; assignee_id: string | null }[],
): { projectId: string; profileId: string; tasks: number }[] {
  const byProject = new Map<string, (string | null)[]>();
  for (const t of tasks)
    byProject.set(t.project_id, [
      ...(byProject.get(t.project_id) || []),
      t.assignee_id,
    ]);
  const result = [];
  for (const [projectId, assignees] of byProject) {
    const people = new Set(assignees.filter((a): a is string => a !== null));
    if (assignees.length >= 2 && people.size === 1)
      result.push({
        projectId,
        profileId: [...people][0]!,
        tasks: assignees.filter(Boolean).length,
      });
  }
  return result;
}
