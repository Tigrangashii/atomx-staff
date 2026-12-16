import type {
  DecisionStatus,
  RiskCategory,
  RiskStatus,
} from "~~/shared/utils/management";
import type { Currency } from "~~/shared/utils/finance";

export interface Risk {
  id: string;
  category: RiskCategory;
  title: string;
  description: string | null;
  project_id: string | null;
  owner_id: string | null;
  probability: number;
  impact: number;
  mitigation: string | null;
  review_on: string | null;
  status: RiskStatus;
  status_reason: string | null;
  revision: number;
}
export interface Decision {
  id: string;
  title: string;
  context: string;
  alternatives: string | null;
  financial_impact: number | null;
  currency: Currency | null;
  project_id: string | null;
  owner_id: string | null;
  evidence_url: string | null;
  status: DecisionStatus;
  decision_note: string | null;
  decided_on: string | null;
  created_by: string | null;
  revision: number;
}
export interface Register {
  actorId: string;
  isDirector: boolean;
  canPropose: boolean;
  today: string;
  risks: Risk[];
  decisions: Decision[];
  projects: { id: string; name: string }[];
  staff: { id: string; full_name: string | null }[];
  people: Record<string, string>;
}
