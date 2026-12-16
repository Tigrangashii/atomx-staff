import type { RoadmapItem } from "~~/shared/utils/roadmap";

export interface Milestone extends RoadmapItem {
  project_id: string;
  phase_id: string | null;
  description: string | null;
  owner_id: string | null;
  status_note: string | null;
  revision: number;
}
export interface Baseline {
  id: string;
  version: number;
  snapshot: { id: string; title: string; planned_date: string | null }[];
  reason: string | null;
  approved_by_name: string;
  approved_at: string;
}
export interface RoadmapData {
  canManage: boolean;
  actorId: string;
  today: string;
  milestones: Milestone[];
  baselines: Baseline[];
  phases: { id: string; name: string; position: number }[];
  tasks: { status: string; completed_at: string | null }[];
  owners: { id: string; full_name: string | null }[];
  people: Record<string, string>;
}
export interface PortfolioRoadmap {
  today: string;
  projects: { id: string; name: string; project_type: string }[];
  milestones: (RoadmapItem & { project_id: string })[];
}
