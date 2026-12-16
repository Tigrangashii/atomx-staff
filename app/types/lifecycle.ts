import type { PhaseStatus, ProjectDecision } from "~~/shared/utils/lifecycle";

export interface Deliverable {
  id: string;
  title: string;
  done: boolean;
  evidence_note: string | null;
  evidence_url: string | null;
  done_by: string | null;
  done_at: string | null;
  revision: number;
}
export interface Phase {
  id: string;
  position: number;
  name: string;
  status: PhaseStatus;
  owner_id: string | null;
  planned_start: string | null;
  planned_end: string | null;
  actual_start: string | null;
  actual_end: string | null;
  entry_criteria: string | null;
  exit_criteria: string | null;
  success_criteria: string | null;
  dependencies: string | null;
  risks: string | null;
  status_reason: string | null;
  revision: number;
  deliverables: Deliverable[];
  /** Present only for the Director. */
  finance: {
    currency: string;
    approved_budget: number | null;
    actual_cost: number | null;
  } | null;
}
export interface LifecycleData {
  canManage: boolean;
  actorId: string;
  today: string;
  phases: Phase[];
  templates: { id: string; name: string }[];
  decisions: {
    id: string;
    decision: ProjectDecision;
    reason: string;
    decided_by_name: string;
    decided_at: string;
  }[];
  people: Record<string, string>;
  owners: { id: string; full_name: string | null }[];
}
