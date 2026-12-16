import type {
  Balance,
  Currency,
  Entry,
  Metric,
  Rate,
} from "~~/shared/utils/finance";

export interface FinanceEntry extends Entry {
  description: string;
  counterparty: string | null;
  invoice_number: string | null;
  due_date: string | null;
  revision: number;
}
export interface FinanceData {
  year: number;
  today: string;
  reporting: Currency;
  projects: { id: string; name: string; is_active: boolean }[];
  metrics: Metric[];
  months: {
    month: string;
    revenue: number | null;
    costs: number | null;
    profit: number | null;
    cashFlow: number | null;
  }[];
  missingRates: number;
  cash: number | null;
  byProject: {
    projectId: string | null;
    revenue: number | null;
    costs: number | null;
    committed: number | null;
    profit: number | null;
  }[];
  budgets: { project_id: string | null; amount: number; currency: Currency }[];
  rates: Rate[];
  balance: Balance | null;
  entries: FinanceEntry[];
}
