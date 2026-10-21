import type { HrCase } from "../types/hr";

export function ownReports(items: HrCase[], actorId: string) {
  return items
    .filter(
      (item) =>
        Boolean(actorId) &&
        item.kind === "report" &&
        item.employee_id === actorId,
    )
    .sort(
      (a, b) =>
        Date.parse(b.created_at) - Date.parse(a.created_at) ||
        b.id.localeCompare(a.id),
    );
}
export const reportFields = [
  { key: "project_name", label: "Projekti", required: true, long: false },
  { key: "content", label: "Çka punove sot?", required: true, long: true },
  {
    key: "completed_tasks",
    label: "Detyrat e përfunduara",
    required: true,
    long: true,
  },
  {
    key: "problems",
    label: "A ke hasur në ndonjë problem?",
    required: false,
    long: true,
  },
  {
    key: "hours_worked",
    label: "Sa orë ke punuar në këtë projekt?",
    required: true,
    long: false,
  },
  {
    key: "project_status",
    label: "Statusi i projektit",
    required: true,
    long: false,
  },
  {
    key: "tomorrow_plan",
    label: "Çfarë planifikon të bësh nesër?",
    required: true,
    long: true,
  },
] as const;
export const reportProjectStatuses = [
  { label: "Completed", value: "completed" },
  { label: "In Progress", value: "in_progress" },
  { label: "Waiting", value: "waiting" },
  { label: "Blocked", value: "blocked" },
];
