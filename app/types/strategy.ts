import type {
  Health,
  KeyResult,
  Measurement,
  Objective,
  ReportingCurrency,
  StrategyPeriod,
} from "~~/shared/utils/okr";

export interface KeyResultView extends KeyResult {
  current: number | null;
  currentOn: string | null;
  progress: number | null;
  pending: number;
  measurements: Measurement[];
}
export interface ObjectiveView extends Objective {
  progress: number | null;
  measured: number;
  total: number;
  health: Health | null;
  keyResults: KeyResultView[];
}
export interface StrategyOverview {
  actor: { id: string; role: "owner" | "manager" | "user" };
  canManage: boolean;
  company: {
    vision: string | null;
    mission: string | null;
    reporting_currency: ReportingCurrency;
    revision: number;
    updated_at: string;
  } | null;
  periods: StrategyPeriod[];
  period: StrategyPeriod | null;
  today: string;
  elapsed: number;
  objectives: ObjectiveView[];
  people: Record<string, string>;
  staff: { id: string; full_name: string; role: string }[];
  departments: { id: string; name: string }[];
  projects: { id: string; name: string; is_active: boolean }[];
}
