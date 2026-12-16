import type { Priority, WorkStatus, WorkType } from "~~/shared/utils/work";

export interface WorkItem {
  id: string;
  number: number;
  project_id: string;
  parent_id: string | null;
  milestone_id: string | null;
  item_type: WorkType;
  category: string;
  priority: Priority;
  title: string;
  description: string | null;
  status: WorkStatus;
  assignee_id: string | null;
  reviewer_id: string | null;
  estimated_hours: number | null;
  actual_hours: number | null;
  remaining_hours: number | null;
  planned_start: string | null;
  due_date: string | null;
  blocked_reason: string | null;
  blocker_owner_id: string | null;
  evidence_note: string | null;
  repeat_every: "day" | "week" | "month" | null;
  revision: number;
  dependsOn: string[];
  criteria: {
    id: string;
    title: string;
    mandatory: boolean;
    met: boolean;
    met_by: string | null;
  }[];
}
export interface WorkData {
  /** Director: everything, including cancel, criteria and templates. */
  canManage: boolean;
  /** Director or HR: create, edit and assign tasks. */
  canAssign: boolean;
  actorId: string;
  today: string;
  items: WorkItem[];
  categories: { code: string; label: string; workflow: string[] }[];
  milestones: { id: string; title: string }[];
  members: { id: string; full_name: string | null }[];
  people: Record<string, string>;
}
