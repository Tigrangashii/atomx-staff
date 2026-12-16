import type {
  InvoiceDocument,
  InvoiceLanguage,
  InvoiceLine,
} from "~~/shared/utils/invoices";

export interface InvoiceIssuer {
  legal_name: string | null;
  address: string | null;
  tax_id: string | null;
  vat_id: string | null;
  bank_name: string | null;
  iban: string | null;
  bic: string | null;
  email: string | null;
  phone: string | null;
  number_prefix?: string;
}
export interface InvoiceRow {
  id: string;
  number: string | null;
  status: "draft" | "issued" | "cancelled";
  project_id: string;
  projectName: string;
  client_name: string;
  client_address: string | null;
  client_tax_id: string | null;
  client_business_id: string | null;
  client_phone: string | null;
  client_contact: string | null;
  supply_date: string | null;
  discount_amount: number;
  payment_method: string | null;
  summary: string | null;
  language: InvoiceLanguage;
  currency: string;
  issue_date: string;
  due_date: string;
  vat_percent: number;
  lines: InvoiceLine[];
  notes: string | null;
  net_amount: number | null;
  vat_amount: number | null;
  total_amount: number | null;
  /** The company details as they were when the invoice was issued. */
  issuer: InvoiceDocument["issuer"] | null;
  cancel_reason: string | null;
  revision: number;
}
export interface InvoicesData {
  today: string;
  ready: boolean;
  issuer: InvoiceIssuer;
  projects: {
    id: string;
    name: string;
    clientName: string;
    currency: string;
    contractValue: number | null;
    invoiced: number;
  }[];
  invoices: InvoiceRow[];
}
