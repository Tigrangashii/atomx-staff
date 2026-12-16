import type { PersonLoad } from "~~/shared/utils/capacity";

export interface CapacityPerson extends PersonLoad {
  id: string;
  name: string;
  position: string | null;
  departmentId: string | null;
  schedule: { weeklyHours: number; workDays: number[] } | null;
  skills: { name: string; level: number }[];
  allocations: {
    id: string;
    project_id: string;
    percent: number;
    starts_on: string;
    ends_on: string;
  }[];
  projectIds: string[];
  openTasks: number;
  anyProject: boolean;
}
export interface CapacityData {
  canAllocate: boolean;
  today: string;
  to: string;
  people: CapacityPerson[];
  departments: { id: string; name: string }[];
  skills: { id: string; name: string }[];
  projects: { id: string; name: string }[];
  skillNeeds: { project_id: string; skill: string; min_level: number }[];
  /** Empty for anyone but the Director. */
  costs: { profile_id: string; monthly_cost: number; currency: string }[];
  risks: {
    unassigned: {
      id: string;
      number: number;
      title: string;
      projectId: string;
    }[];
    leaveConflicts: { profileId: string; number: number; title: string }[];
    singlePerson: { projectId: string; profileId: string; tasks: number }[];
  };
}
