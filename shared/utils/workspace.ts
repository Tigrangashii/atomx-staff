import { addDays, mondayOf } from "./capacity.ts";
import { sortWork, type Priority, type WorkStatus } from "./work.ts";

export interface WorkspaceTask {
  id: string;
  number: number;
  title: string;
  project_id: string;
  priority: Priority;
  status: WorkStatus;
  planned_start: string | null;
  due_date: string | null;
  blocked_reason: string | null;
}

const OPEN = (t: WorkspaceTask) =>
  t.status !== "done" && t.status !== "cancelled";

/**
 * What the assignee should look at now. Every open task lands in exactly one
 * group: today (overdue, due today or already started), this week, or later.
 */
export function planTasks<T extends WorkspaceTask>(tasks: T[], today: string) {
  const sunday = addDays(mondayOf(today), 6);
  const groups = { today: [] as T[], week: [] as T[], later: [] as T[] };
  for (const task of sortWork(tasks.filter(OPEN), today)) {
    const started = !["backlog", "ready"].includes(task.status);
    if (started || (task.due_date !== null && task.due_date <= today))
      groups.today.push(task);
    else if (task.due_date !== null && task.due_date <= sunday)
      groups.week.push(task);
    else groups.later.push(task);
  }
  return groups;
}

export interface ReportDraft {
  projectName: string;
  todayWork: string;
  completedTasks: string;
  problems: string;
  tomorrowPlan: string;
  projectStatus: "completed" | "in_progress" | "blocked";
}

const lines = (tasks: WorkspaceTask[], extra?: (t: WorkspaceTask) => string) =>
  tasks
    .map((t) => `- #${t.number} ${t.title}${extra ? extra(t) : ""}`)
    .join("\n");

/**
 * Daily report text for one project, built only from recorded task data.
 * Hours are left to the employee: tasks do not record time per day.
 */
export function reportDraft(input: {
  projectId: string;
  projectName: string;
  today: string;
  /** Tasks the employee changed today. */
  touched: WorkspaceTask[];
  /** The employee's open tasks. */
  open: WorkspaceTask[];
}): ReportDraft {
  const touched = input.touched.filter((t) => t.project_id === input.projectId);
  const open = input.open.filter(
    (t) => t.project_id === input.projectId && OPEN(t),
  );
  const done = touched.filter((t) => t.status === "done");
  const blocked = open.filter((t) => t.blocked_reason);
  const next = sortWork(
    open.filter((t) => !t.blocked_reason),
    input.today,
  ).slice(0, 5);
  return {
    projectName: input.projectName,
    todayWork: lines(touched),
    completedTasks: lines(done),
    problems: lines(blocked, (t) => `: ${t.blocked_reason}`),
    tomorrowPlan: lines(next),
    projectStatus: blocked.length
      ? "blocked"
      : open.length
        ? "in_progress"
        : "completed",
  };
}
