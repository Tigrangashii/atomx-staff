export const WORK_TYPES = {
  epic: "Epic",
  feature: "Feature",
  task: "Detyrë",
  subtask: "Nëndetyrë",
} as const;
export type WorkType = keyof typeof WORK_TYPES;

export const PRIORITIES = {
  low: "E ulët",
  medium: "Mesatare",
  high: "E lartë",
  urgent: "Urgjente",
} as const;
export type Priority = keyof typeof PRIORITIES;

export const WORK_STATUSES = {
  backlog: "Backlog",
  in_progress: "In Progress",
  review: "In Review",
  done: "Done",
  cancelled: "E anuluar",
  // Older steps, kept so that earlier history entries stay readable.
  ready: "Gati",
  code_review: "Code review",
  qa: "QA",
  approval: "Aprovim",
  ready_for_release: "Gati për publikim",
  deployed: "E publikuar",
} as const;
export type WorkStatus = keyof typeof WORK_STATUSES;

/** The workflow every category uses. */
export const WORKFLOW: WorkStatus[] = [
  "backlog",
  "in_progress",
  "review",
  "done",
];

/** Board columns; `key` is the status a card gets when dropped there. */
export const BOARD_COLUMNS = [
  { key: "backlog", label: "Backlog", statuses: ["backlog", "ready"] },
  { key: "in_progress", label: "In Progress", statuses: ["in_progress"] },
  {
    key: "review",
    label: "In Review",
    statuses: [
      "review",
      "code_review",
      "qa",
      "approval",
      "ready_for_release",
      "deployed",
    ],
  },
  { key: "done", label: "Done", statuses: ["done"] },
] as const;

export type WorkRole = "director" | "reviewer" | "assignee" | "member";

/**
 * Moves the UI may offer; public.work_move_item is the authority and also
 * checks criteria, dependencies, subtasks and blockers.
 */
export function allowedMoves(
  workflow: string[],
  item: { status: WorkStatus; hasReviewer: boolean; blocked: boolean },
  role: WorkRole,
): { status: WorkStatus; direction: "forward" | "back" | "cancel" }[] {
  if (role === "member") return [];
  if (item.status === "cancelled")
    return role === "director"
      ? [{ status: "backlog", direction: "back" }]
      : [];
  const moves: {
    status: WorkStatus;
    direction: "forward" | "back" | "cancel";
  }[] = [];
  const at = workflow.indexOf(item.status);
  const next = workflow[at + 1] as WorkStatus | undefined;
  const reviewerOnly =
    role === "assignee" &&
    item.hasReviewer &&
    (item.status === "review" || item.status === "approval" || next === "done");
  if (next && !item.blocked && !reviewerOnly)
    moves.push({ status: next, direction: "forward" });
  const reopenByAssignee =
    item.status === "done" && role === "assignee" && item.hasReviewer;
  if (at > 0 && !reopenByAssignee)
    moves.push({
      status: workflow[at - 1] as WorkStatus,
      direction: "back",
    });
  if (role === "director")
    moves.push({ status: "cancelled", direction: "cancel" });
  return moves;
}

export function isWorkOverdue(
  item: { status: WorkStatus; due_date: string | null },
  today: string,
) {
  return (
    item.due_date !== null &&
    item.due_date < today &&
    item.status !== "done" &&
    item.status !== "cancelled"
  );
}

const WEIGHT: Record<Priority, number> = {
  urgent: 0,
  high: 1,
  medium: 2,
  low: 3,
};
/** Overdue first, then priority, then the nearest due date. */
export function sortWork<
  T extends {
    status: WorkStatus;
    due_date: string | null;
    priority: Priority;
    number: number;
  },
>(items: T[], today: string): T[] {
  return [...items].sort(
    (a, b) =>
      Number(isWorkOverdue(b, today)) - Number(isWorkOverdue(a, today)) ||
      WEIGHT[a.priority] - WEIGHT[b.priority] ||
      (a.due_date || "9999").localeCompare(b.due_date || "9999") ||
      a.number - b.number,
  );
}
