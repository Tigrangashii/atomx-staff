/**
 * Management finance. All money maths runs on integer cents. A figure that
 * cannot be computed honestly is null with a reason, never 0.
 */
export const CURRENCIES = ["EUR", "CHF", "USD"] as const;
export type Currency = (typeof CURRENCIES)[number];

export const COST_CATEGORIES = {
  salaries: "Pagat",
  employer_contributions: "Kontributet e punëdhënësit",
  infrastructure: "Infrastruktura",
  ai_api: "AI API",
  software: "Abonime softuerike",
  contractor: "Kontraktorë",
  payment_fees: "Tarifat e pagesave",
  marketing: "Marketing",
  sales: "Shitje",
  administration: "Administratë",
  other_cost: "Kosto tjetër",
} as const;
export const REVENUE_CATEGORIES = {
  subscription: "Abonime (e përsëritur)",
  project: "Projekt klienti",
  other_revenue: "Të ardhura tjera",
} as const;
export const CATEGORY_LABELS: Record<string, string> = {
  ...COST_CATEGORIES,
  ...REVENUE_CATEGORIES,
};
/** Cost of delivering what is sold; everything else is operating expense. */
export const DIRECT_COSTS = new Set([
  "infrastructure",
  "ai_api",
  "contractor",
  "payment_fees",
]);

export const STAGES = {
  planned: "Planifikuar",
  committed: "E angazhuar",
  accrued: "E akruar",
  invoiced: "E faturuar",
  paid: "E paguar",
  void: "E anuluar",
} as const;
export type Stage = keyof typeof STAGES;
/** Stages that count as earned revenue or incurred cost. */
const RECOGNISED: Stage[] = ["accrued", "invoiced", "paid"];

export interface Entry {
  id: string;
  kind: "cost" | "revenue";
  category: string;
  stage: Stage;
  amount: number;
  currency: Currency;
  entry_date: string;
  paid_on: string | null;
  project_id: string | null;
  allocations: { project_id: string; percent: number }[];
  /** Part payments of an invoice, in the entry's currency. */
  payments?: Payment[];
}
export interface Payment {
  id?: string;
  amount: number;
  paid_on: string;
  note?: string | null;
}

/**
 * Money that actually moved: each part payment on its own date, and whatever
 * was left when the whole entry was marked paid.
 */
export function cashMoves(entry: Entry): { amount: number; paid_on: string }[] {
  const parts = (entry.payments || []).map((p) => ({
    amount: Number(p.amount),
    paid_on: p.paid_on,
  }));
  if (!entry.paid_on) return parts;
  const left =
    Math.round(entry.amount * 100) -
    parts.reduce((n, p) => n + Math.round(p.amount * 100), 0);
  return left > 0
    ? [...parts, { amount: left / 100, paid_on: entry.paid_on }]
    : parts;
}

export interface Rate {
  currency: Currency;
  rate_date: string;
  eur_per_unit: number;
}

/** Value of one unit in EUR using the latest rate on or before the date. */
function eurPerUnit(
  currency: Currency,
  date: string,
  rates: Rate[],
): number | null {
  if (currency === "EUR") return 1;
  let best: Rate | null = null;
  for (const r of rates)
    if (
      r.currency === currency &&
      r.rate_date <= date &&
      (!best || r.rate_date > best.rate_date)
    )
      best = r;
  return best ? best.eur_per_unit : null;
}

/** Converted amount in cents, or null when a historical rate is missing. */
export function convertCents(
  amount: number,
  from: Currency,
  to: Currency,
  date: string,
  rates: Rate[],
): number | null {
  const cents = Math.round(amount * 100);
  if (from === to) return cents;
  const a = eurPerUnit(from, date, rates);
  const b = eurPerUnit(to, date, rates);
  return a === null || b === null ? null : Math.round((cents * a) / b);
}

export interface Metric {
  key: string;
  label: string;
  /** Money in major units, or a ratio between 0 and 1, or months. */
  value: number | null;
  unit: "money" | "percent" | "months";
  formula: string;
  /** Why the value is unknown. */
  missing?: string;
}

interface Sums {
  revenue: number;
  recurring: number;
  direct: number;
  operating: number;
  /** Sales costs that grow with what is sold (a part of operating). */
  selling: number;
  cashIn: number;
  cashOut: number;
}
const emptySums = (): Sums => ({
  revenue: 0,
  recurring: 0,
  direct: 0,
  operating: 0,
  selling: 0,
  cashIn: 0,
  cashOut: 0,
});

interface Converted {
  entry: Entry;
  /** In reporting currency, on the accrual date and on each payment date. */
  accrual: number | null;
  cash: { paid_on: string; cents: number | null }[];
}
function convertAll(entries: Entry[], rates: Rate[], to: Currency) {
  return entries
    .filter((e) => e.stage !== "void")
    .map((entry): Converted => ({
      entry,
      accrual: convertCents(
        entry.amount,
        entry.currency,
        to,
        entry.entry_date,
        rates,
      ),
      cash: cashMoves(entry).map((m) => ({
        paid_on: m.paid_on,
        cents: convertCents(m.amount, entry.currency, to, m.paid_on, rates),
      })),
    }));
}
const within = (date: string, from: string, to: string) =>
  date >= from && date <= to;

function sum(rows: Converted[], from: string, to: string) {
  const s = emptySums();
  let missingRates = 0;
  for (const { entry, accrual, cash } of rows) {
    if (
      RECOGNISED.includes(entry.stage) &&
      within(entry.entry_date, from, to)
    ) {
      if (accrual === null) missingRates++;
      else if (entry.kind === "revenue") {
        s.revenue += accrual;
        if (entry.category === "subscription") s.recurring += accrual;
      } else if (DIRECT_COSTS.has(entry.category)) s.direct += accrual;
      else {
        s.operating += accrual;
        if (entry.category === "sales") s.selling += accrual;
      }
    }
    for (const move of cash) {
      if (!within(move.paid_on, from, to)) continue;
      if (move.cents === null) missingRates++;
      else if (entry.kind === "revenue") s.cashIn += move.cents;
      else s.cashOut += move.cents;
    }
  }
  return { s, missingRates };
}

const money = (cents: number) => cents / 100;
const lastDay = (year: number, month: number) =>
  new Date(Date.UTC(year, month, 0)).toISOString().slice(0, 10);
export function monthRange(month: string) {
  const [y, m] = month.split("-").map(Number);
  return { from: `${month}-01`, to: lastDay(y!, m!) };
}
export function previousMonth(month: string, back = 1): string {
  const [y, m] = month.split("-").map(Number);
  return new Date(Date.UTC(y!, m! - 1 - back, 1)).toISOString().slice(0, 7);
}

export interface Balance {
  as_of: string;
  amount: number;
  currency: Currency;
}

export function financeReport(input: {
  entries: Entry[];
  rates: Rate[];
  reporting: Currency;
  year: number;
  today: string;
  balance: Balance | null;
}) {
  const { reporting, rates, today, year } = input;
  const rows = convertAll(input.entries, rates, reporting);
  const from = `${year}-01-01`;
  const to = `${year}-12-31`;
  const { s, missingRates } = sum(rows, from, to);
  const incomplete = missingRates
    ? `Mungon kursi i këmbimit për ${missingRates} transaksione.`
    : undefined;
  const gross = s.revenue - s.direct;
  const operatingProfit = gross - s.operating;
  const metric = (
    key: string,
    label: string,
    value: number | null,
    unit: Metric["unit"],
    formula: string,
    missing?: string,
  ): Metric => ({
    key,
    label,
    unit,
    formula,
    value: incomplete ? null : value,
    missing: incomplete || (value === null ? missing : undefined),
  });
  const noRevenue = "Nuk ka të ardhura në këtë periudhë.";
  // Nothing recorded is not the same as zero.
  const active = rows.filter((r) => r.entry.stage !== "planned");
  const booked = active.some(
    (r) =>
      RECOGNISED.includes(r.entry.stage) &&
      within(r.entry.entry_date, from, to),
  );
  const moved = active.some((r) =>
    r.cash.some((m) => within(m.paid_on, from, to)),
  );
  const noEntries = "Ende pa transaksione të regjistruara.";
  const noPayments = "Ende pa pagesa të regjistruara.";

  // Recurring revenue and burn look at full months already finished.
  const lastMonth = previousMonth(today.slice(0, 7));
  const month = monthRange(lastMonth);
  const recent = sum(rows, month.from, month.to);
  const burnMonths = [1, 2, 3].map((n) => {
    const r = monthRange(previousMonth(today.slice(0, 7), n));
    return sum(rows, r.from, r.to);
  });
  const burnMissingRate = burnMonths.some((m) => m.missingRates);
  const paidMonths = burnMonths.filter((m) => m.s.cashIn || m.s.cashOut);
  const burn =
    paidMonths.length === 3 && !burnMissingRate
      ? burnMonths.reduce((n, m) => n + m.s.cashOut - m.s.cashIn, 0) / 3
      : null;
  const mrr =
    recent.s.recurring && !recent.missingRates ? recent.s.recurring : null;

  let cash: number | null = null;
  if (input.balance) {
    const start = convertCents(
      input.balance.amount,
      input.balance.currency,
      reporting,
      input.balance.as_of,
      rates,
    );
    const since = rows.flatMap((r) =>
      r.cash
        .filter((m) => m.paid_on > input.balance!.as_of)
        .map((m) => ({ kind: r.entry.kind, cents: m.cents })),
    );
    if (start !== null && since.every((m) => m.cents !== null))
      cash = since.reduce(
        (n, m) => n + (m.kind === "revenue" ? m.cents! : -m.cents!),
        start,
      );
  }
  const runway =
    cash !== null && burn !== null && burn > 0
      ? Math.max(0, cash / burn)
      : null;

  const metrics: Metric[] = [
    metric(
      "revenue",
      "Të ardhurat",
      booked ? money(s.revenue) : null,
      "money",
      "Të ardhurat e akruara, faturuara ose paguara, sipas datës së transaksionit.",
      noEntries,
    ),
    metric(
      "gross_profit",
      "Fitimi bruto",
      booked ? money(gross) : null,
      "money",
      "Të ardhurat − kostot direkte (infrastrukturë, AI API, kontraktorë, tarifa pagesash).",
      noEntries,
    ),
    metric(
      "gross_margin",
      "Marzhi bruto",
      s.revenue ? gross / s.revenue : null,
      "percent",
      "Fitimi bruto ÷ të ardhurat.",
      noRevenue,
    ),
    metric(
      "contribution_margin",
      "Marzhi i kontributit",
      s.revenue ? (gross - s.selling) / s.revenue : null,
      "percent",
      "(Të ardhurat − kostot direkte − kostot e shitjes) ÷ të ardhurat.",
      noRevenue,
    ),
    metric(
      "operating_profit",
      "Fitimi operativ",
      booked ? money(operatingProfit) : null,
      "money",
      "Fitimi bruto − shpenzimet operative.",
      noEntries,
    ),
    metric(
      "operating_margin",
      "Marzhi operativ",
      s.revenue ? operatingProfit / s.revenue : null,
      "percent",
      "Fitimi operativ ÷ të ardhurat.",
      noRevenue,
    ),
    metric(
      "roi",
      "Kthimi mbi shpenzimin (ROI)",
      s.direct + s.operating
        ? operatingProfit / (s.direct + s.operating)
        : null,
      "percent",
      "Fitimi operativ ÷ të gjitha kostot e periudhës.",
      "Ende pa kosto të regjistruara.",
    ),
    metric(
      "cash_flow",
      "Rrjedha e parasë",
      moved ? money(s.cashIn - s.cashOut) : null,
      "money",
      "Pagesat e arkëtuara − pagesat e kryera, sipas datës së pagesës.",
      noPayments,
    ),
    {
      key: "mrr",
      label: `MRR (${lastMonth})`,
      unit: "money",
      value: mrr === null ? null : money(mrr),
      formula: "Të ardhurat nga abonimet në muajin e fundit të plotë.",
      missing:
        mrr === null
          ? recent.missingRates
            ? "Mungon kursi i këmbimit."
            : "Nuk ka të ardhura nga abonimet muajin e kaluar."
          : undefined,
    },
    {
      key: "arr",
      label: "ARR",
      unit: "money",
      value: mrr === null ? null : money(mrr * 12),
      formula: "MRR × 12.",
      missing: mrr === null ? "Kërkon MRR." : undefined,
    },
    {
      key: "burn",
      label: "Burn mujor",
      unit: "money",
      value: burn === null ? null : money(Math.round(burn)),
      formula:
        "Mesatarja e (pagesat e kryera − arkëtimet) në 3 muajt e fundit të plotë. Negative = fitim.",
      missing:
        burn === null
          ? burnMissingRate
            ? "Mungon kursi i këmbimit."
            : "Duhen pagesa në secilin nga 3 muajt e fundit."
          : undefined,
    },
    {
      key: "runway",
      label: "Runway",
      unit: "months",
      value: runway === null ? null : Math.round(runway * 10) / 10,
      formula:
        "Paraja e disponueshme (gjendja e fundit + pagesat pas saj) ÷ burn mujor.",
      missing:
        runway === null
          ? cash === null
            ? "Vendos gjendjen e llogarisë bankare."
            : burn === null
              ? "Kërkon burn mujor."
              : "Nuk ka burn: kompania nuk po shpenzon më shumë se arkëton."
          : undefined,
    },
  ];

  const months = Array.from({ length: 12 }, (_, i) => {
    const key = `${year}-${String(i + 1).padStart(2, "0")}`;
    const r = monthRange(key);
    const m = sum(rows, r.from, r.to);
    const known = !m.missingRates;
    return {
      month: key,
      revenue: known ? money(m.s.revenue) : null,
      costs: known ? money(m.s.direct + m.s.operating) : null,
      profit: known ? money(m.s.revenue - m.s.direct - m.s.operating) : null,
      cashFlow: known ? money(m.s.cashIn - m.s.cashOut) : null,
    };
  });

  return {
    metrics,
    months,
    missingRates,
    cash: cash === null ? null : money(cash),
  };
}

/**
 * Per-project view for one year. Shared costs are split by their allocation
 * percentages; the unallocated remainder is reported under projectId null.
 */
export function byProject(
  entries: Entry[],
  rates: Rate[],
  reporting: Currency,
  year: number,
) {
  type Row = {
    revenue: number;
    costs: number;
    committed: number;
    missing: number;
  };
  const result = new Map<string | null, Row>();
  const row = (id: string | null) => {
    let r = result.get(id);
    if (!r) {
      r = { revenue: 0, costs: 0, committed: 0, missing: 0 };
      result.set(id, r);
    }
    return r;
  };
  for (const { entry, accrual } of convertAll(entries, rates, reporting)) {
    if (!entry.entry_date.startsWith(`${year}-`)) continue;
    if (entry.stage === "planned") continue;
    const shares: [string | null, number][] = [];
    if (entry.allocations.length) {
      let left = accrual ?? 0;
      let percent = 100;
      for (const a of entry.allocations) {
        const part = Math.round(((accrual ?? 0) * a.percent) / 100);
        shares.push([a.project_id, part]);
        left -= part;
        percent -= a.percent;
      }
      // Cents are never lost: the company keeps exactly what is left.
      if (percent > 0.001) shares.push([null, left]);
    } else shares.push([entry.project_id, accrual ?? 0]);
    for (const [id, cents] of shares) {
      const r = row(id);
      if (accrual === null) r.missing++;
      else if (entry.stage === "committed") {
        if (entry.kind === "cost") r.committed += cents;
      } else if (entry.kind === "revenue") r.revenue += cents;
      else r.costs += cents;
    }
  }
  return [...result.entries()].map(([projectId, r]) => ({
    projectId,
    revenue: r.missing ? null : money(r.revenue),
    costs: r.missing ? null : money(r.costs),
    committed: r.missing ? null : money(r.committed),
    profit: r.missing ? null : money(r.revenue - r.costs),
  }));
}

/** Share of a cost budget already used, counting commitments. */
export function budgetUse(
  budget: number | null,
  spent: number | null,
  committed: number | null,
) {
  if (budget === null || spent === null || committed === null) return null;
  const used = Math.round((spent + committed) * 100) / 100;
  return {
    used,
    left: Math.round((budget - used) * 100) / 100,
    share: budget > 0 ? used / budget : null,
  };
}

export function formatMoney(value: number | null, currency: string): string {
  if (value === null) return "e panjohur";
  const [whole, cents] = Math.abs(value).toFixed(2).split(".");
  const grouped = whole!.replace(/\B(?=(\d{3})+(?!\d))/g, "'");
  return `${value < 0 ? "−" : ""}${grouped}.${cents} ${currency}`;
}
