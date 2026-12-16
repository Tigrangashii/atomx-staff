/**
 * Sales figures. Same rule as finance: a figure that cannot be computed from
 * recorded data is null with a reason, never 0.
 */
import {
  convertCents,
  monthRange,
  previousMonth,
  type Currency,
  type Rate,
} from "./finance.ts";

export const LEAD_STAGES = {
  new: "I ri",
  contacted: "Kontaktuar",
  demo: "Demo",
  proposal: "Ofertë",
  won: "Fituar",
  lost: "Humbur",
} as const;
export type LeadStage = keyof typeof LEAD_STAGES;
export const OPEN_STAGES: LeadStage[] = [
  "new",
  "contacted",
  "demo",
  "proposal",
];

export const CHANNELS = {
  social: "Rrjete sociale",
  search: "Kërkim (Google)",
  event: "Event",
  email: "Email",
  referral: "Rekomandim",
  other: "Tjetër",
} as const;
export type Channel = keyof typeof CHANNELS;

export interface Subscription {
  customer_id: string;
  price_monthly: number;
  currency: Currency;
  started_on: string;
  ended_on: string | null;
}
export interface Campaign {
  id: string;
  spend: number | null;
  currency: Currency;
  starts_on: string;
}
export interface CustomerRow {
  id: string;
  since: string;
  campaign_id: string | null;
}

/** Active on a date: started by then and not yet ended. */
const activeOn = (s: Subscription, date: string) =>
  s.started_on <= date && (s.ended_on === null || s.ended_on > date);

export interface SalesMetric {
  key: string;
  label: string;
  value: number | null;
  unit: "money" | "percent" | "count" | "ratio" | "months";
  formula: string;
  missing?: string;
}

export function salesMetrics(input: {
  subscriptions: Subscription[];
  customers: CustomerRow[];
  campaigns: Campaign[];
  rates: Rate[];
  reporting: Currency;
  today: string;
}): SalesMetric[] {
  const { subscriptions, today, rates, reporting } = input;
  const active = subscriptions.filter((s) => activeOn(s, today));
  const activeCustomers = new Set(active.map((s) => s.customer_id)).size;

  let mrrCents: number | null = 0;
  for (const s of active) {
    const cents = convertCents(
      s.price_monthly,
      s.currency,
      reporting,
      today,
      rates,
    );
    mrrCents = cents === null || mrrCents === null ? null : mrrCents + cents;
  }
  const mrr = active.length && mrrCents !== null ? mrrCents / 100 : null;
  const arpu =
    mrr !== null && activeCustomers
      ? Math.round((mrr / activeCustomers) * 100) / 100
      : null;

  // Churn of the last full month.
  const month = monthRange(previousMonth(today.slice(0, 7)));
  const atStart = new Set(
    subscriptions
      .filter((s) => activeOn(s, month.from))
      .map((s) => s.customer_id),
  );
  const atEnd = new Set(
    subscriptions
      .filter((s) => activeOn(s, month.to))
      .map((s) => s.customer_id),
  );
  const lost = [...atStart].filter((id) => !atEnd.has(id)).length;
  const churn = atStart.size ? lost / atStart.size : null;

  // Revenue lost and kept among last month's starting customers.
  const mrrByCustomer = (date: string) => {
    const totals = new Map<string, number>();
    let missing = false;
    for (const s of subscriptions.filter((x) => activeOn(x, date))) {
      // One rate for both dates, so exchange moves are not counted as churn.
      const cents = convertCents(
        s.price_monthly,
        s.currency,
        reporting,
        month.to,
        rates,
      );
      if (cents === null) missing = true;
      else totals.set(s.customer_id, (totals.get(s.customer_id) || 0) + cents);
    }
    return missing ? null : totals;
  };
  const startMrr = mrrByCustomer(month.from);
  const endMrr = mrrByCustomer(month.to);
  let revenueChurn: number | null = null;
  let nrr: number | null = null;
  if (startMrr?.size && endMrr) {
    let base = 0;
    let kept = 0;
    let gone = 0;
    for (const [id, before] of startMrr) {
      const after = endMrr.get(id) || 0;
      base += before;
      kept += after;
      gone += Math.max(0, before - after);
    }
    revenueChurn = gone / base;
    nrr = kept / base;
  }

  // Acquisition cost over the last 90 days.
  const from = new Date(Date.parse(`${today}T00:00:00Z`) - 90 * 86_400_000)
    .toISOString()
    .slice(0, 10);
  const recent = input.campaigns.filter(
    (c) => c.starts_on >= from && c.starts_on <= today && c.spend !== null,
  );
  let spend: number | null = recent.length ? 0 : null;
  for (const c of recent) {
    const cents = convertCents(
      c.spend!,
      c.currency,
      reporting,
      c.starts_on,
      rates,
    );
    spend = cents === null || spend === null ? null : spend + cents / 100;
  }
  const ids = new Set(recent.map((c) => c.id));
  const acquired = input.customers.filter(
    (c) => c.campaign_id && ids.has(c.campaign_id) && c.since >= from,
  ).length;
  const cac =
    spend !== null && acquired
      ? Math.round((spend / acquired) * 100) / 100
      : null;
  const ltv =
    arpu !== null && churn ? Math.round((arpu / churn) * 100) / 100 : null;
  const ratio = ltv !== null && cac ? Math.round((ltv / cac) * 10) / 10 : null;
  const payback =
    cac !== null && arpu ? Math.round((cac / arpu) * 10) / 10 : null;
  const noBase =
    startMrr === null || endMrr === null
      ? "Mungon kursi i këmbimit."
      : "Nuk kishte klientë në fillim të muajit të kaluar.";

  const m = (
    key: string,
    label: string,
    value: number | null,
    unit: SalesMetric["unit"],
    formula: string,
    missing: string,
  ): SalesMetric => ({
    key,
    label,
    value,
    unit,
    formula,
    missing: value === null ? missing : undefined,
  });
  return [
    m(
      "customers",
      "Klientë aktivë",
      subscriptions.length ? activeCustomers : null,
      "count",
      "Klientët me së paku një abonim aktiv sot.",
      "Ende pa abonime.",
    ),
    m(
      "mrr",
      "MRR",
      mrr,
      "money",
      "Shuma e çmimeve mujore të abonimeve aktive.",
      active.length ? "Mungon kursi i këmbimit." : "Ende pa abonime aktive.",
    ),
    m(
      "churn",
      "Churn mujor",
      churn,
      "percent",
      "Klientët e humbur muajin e kaluar ÷ klientët në fillim të atij muaji.",
      "Nuk kishte klientë në fillim të muajit të kaluar.",
    ),
    m(
      "cac",
      "CAC",
      cac,
      "money",
      "Shpenzimi i fushatave të 90 ditëve të fundit ÷ klientët që erdhën prej tyre.",
      spend === null
        ? "Asnjë fushatë me shpenzim në 90 ditët e fundit."
        : "Ende asnjë klient nga këto fushata.",
    ),
    m(
      "ltv",
      "LTV",
      ltv,
      "money",
      "Të ardhura mujore për klient ÷ churn mujor. Vlerësim mbi të ardhurat, jo mbi fitimin.",
      churn === 0
        ? "Asnjë klient i humbur: ende s'mund të vlerësohet."
        : "Kërkon MRR dhe churn.",
    ),
    m(
      "ltv_cac",
      "LTV / CAC",
      ratio,
      "ratio",
      "Sa herë kthehet kostoja e një klienti. Zakonisht synohet mbi 3.",
      "Kërkon LTV dhe CAC.",
    ),
    m(
      "cac_payback",
      "Kthimi i CAC",
      payback,
      "months",
      "CAC ÷ të ardhurat mujore për klient. Mbi të ardhurat, jo mbi fitimin.",
      "Kërkon CAC dhe MRR.",
    ),
    m(
      "revenue_churn",
      "Humbja e të ardhurave",
      revenueChurn,
      "percent",
      "Të ardhurat mujore të humbura muajin e kaluar ÷ ato në fillim të muajit.",
      noBase,
    ),
    m(
      "nrr",
      "Mbajtja neto (NRR)",
      nrr,
      "percent",
      "Të ardhurat mujore sot nga klientët e fillimit të muajit ÷ ato të atëhershme. Mbi 100% = po rriten.",
      noBase,
    ),
  ];
}

export function pipelineSummary(
  leads: { stage: LeadStage; value_monthly: number | null }[],
) {
  const stages = (Object.keys(LEAD_STAGES) as LeadStage[]).map((stage) => ({
    stage,
    count: leads.filter((l) => l.stage === stage).length,
  }));
  const won = leads.filter((l) => l.stage === "won").length;
  const closed = won + leads.filter((l) => l.stage === "lost").length;
  return {
    stages,
    open: leads.filter((l) => OPEN_STAGES.includes(l.stage)).length,
    /** Share of closed leads that became customers; null until one closes. */
    winRate: closed ? won / closed : null,
  };
}
