import type {
  Channel,
  LeadStage,
  SalesMetric,
} from "~~/shared/utils/commercial";
import type { Currency } from "~~/shared/utils/finance";

export interface Lead {
  id: string;
  name: string;
  contact_name: string | null;
  email: string | null;
  phone: string | null;
  project_id: string | null;
  market_id: string | null;
  campaign_id: string | null;
  owner_id: string | null;
  stage: LeadStage;
  value_monthly: number | null;
  currency: Currency;
  next_step: string | null;
  next_step_on: string | null;
  lost_reason: string | null;
  revision: number;
}
export interface CommercialData {
  actorId: string;
  canManage: boolean;
  today: string;
  reporting: Currency;
  leads: Lead[];
  markets: { id: string; name: string }[];
  projects: { id: string; name: string }[];
  staff: { id: string; full_name: string | null }[];
  people: Record<string, string>;
  pipeline: { open: number; winRate: number | null };
  metrics: SalesMetric[];
  plans: {
    id: string;
    name: string;
    project_id: string;
    price_monthly: number;
    currency: Currency;
    active: boolean;
  }[];
  campaigns: {
    id: string;
    name: string;
    channel: Channel;
    market_id: string | null;
    starts_on: string;
    spend: number | null;
    currency: Currency;
    leads: number;
    customers: number;
    costPerCustomer: number | null;
  }[];
  customers: {
    id: string;
    name: string;
    market_id: string | null;
    since: string;
    items: CustomerItem[];
    subscriptions: {
      id: string;
      plan_id: string;
      price_monthly: number;
      currency: Currency;
      started_on: string;
      ended_on: string | null;
      end_reason: string | null;
    }[];
  }[];
}

export interface CustomerItem {
  id: string;
  kind: "onboarding" | "support" | "feedback";
  title: string;
  rating: number | null;
  done: boolean;
  resolution: string | null;
  created_at: string;
}
