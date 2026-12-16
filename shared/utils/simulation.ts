/**
 * Subscription business simulation. Deterministic: the same assumptions always
 * give the same result. Everything here is a forecast, never an actual.
 */
export interface Assumptions {
  price: number;
  startCustomers: number;
  newPerMonth: number;
  /** Monthly growth of new customers, percent. */
  acquisitionGrowth: number;
  /** Most new customers the team can onboard in a month. */
  maxNewPerMonth: number | null;
  /** Size of the reachable market; active customers never exceed it. */
  marketSize: number | null;
  churn: number;
  cac: number;
  fixedMarketing: number;
  employees: number;
  salary: number;
  employerContribution: number;
  /** One more employee is needed for every this many customers. */
  customersPerEmployee: number | null;
  infraFixed: number;
  infraPerCustomer: number;
  aiPerCustomer: number;
  paymentFee: number;
  salesCommission: number;
  otherFixed: number;
  tax: number;
  startingCash: number;
  investment: number;
  investmentMonth: number;
  /** Months between earning revenue and receiving the money. */
  collectionDelay: number;
}

export const HORIZONS = [12, 24, 36, 60] as const;

type Field = {
  key: keyof Assumptions;
  label: string;
  group: "Klientët" | "Marketing dhe shitje" | "Ekipi" | "Kostot" | "Paraja";
  required?: boolean;
  optional?: boolean;
  max?: number;
  hint?: string;
};
export const FIELDS: Field[] = [
  {
    key: "price",
    label: "Çmimi mujor për klient",
    group: "Klientët",
    required: true,
  },
  { key: "startCustomers", label: "Klientë sot", group: "Klientët" },
  {
    key: "newPerMonth",
    label: "Klientë të rinj në muaj",
    group: "Klientët",
    required: true,
  },
  {
    key: "acquisitionGrowth",
    label: "Rritja mujore e klientëve të rinj (%)",
    group: "Klientët",
    max: 100,
  },
  {
    key: "churn",
    label: "Largimi mujor i klientëve (%)",
    group: "Klientët",
    required: true,
    max: 100,
  },
  {
    key: "marketSize",
    label: "Madhësia e tregut (klientë)",
    group: "Klientët",
    optional: true,
    hint: "Bosh = pa kufi",
  },
  {
    key: "cac",
    label: "Kosto për klient të ri (CAC)",
    group: "Marketing dhe shitje",
  },
  {
    key: "fixedMarketing",
    label: "Marketing fiks në muaj",
    group: "Marketing dhe shitje",
  },
  {
    key: "maxNewPerMonth",
    label: "Kapaciteti: maks. klientë të rinj në muaj",
    group: "Marketing dhe shitje",
    optional: true,
    hint: "Bosh = pa kufi",
  },
  {
    key: "salesCommission",
    label: "Komisioni i shitjes (% e të ardhurave)",
    group: "Marketing dhe shitje",
    max: 100,
  },
  { key: "employees", label: "Punonjës sot", group: "Ekipi" },
  { key: "salary", label: "Paga mujore mesatare", group: "Ekipi" },
  {
    key: "employerContribution",
    label: "Kontributet e punëdhënësit (%)",
    group: "Ekipi",
    max: 100,
  },
  {
    key: "customersPerEmployee",
    label: "Klientë për punonjës",
    group: "Ekipi",
    optional: true,
    hint: "Bosh = pa punësime të reja",
  },
  { key: "infraFixed", label: "Infrastruktura fikse në muaj", group: "Kostot" },
  {
    key: "infraPerCustomer",
    label: "Infrastruktura për klient",
    group: "Kostot",
  },
  { key: "aiPerCustomer", label: "Kosto AI për klient", group: "Kostot" },
  {
    key: "paymentFee",
    label: "Tarifa e pagesave (%)",
    group: "Kostot",
    max: 100,
  },
  { key: "otherFixed", label: "Kosto tjera fikse në muaj", group: "Kostot" },
  { key: "tax", label: "Tatimi mbi fitimin (%)", group: "Kostot", max: 100 },
  { key: "startingCash", label: "Paraja në fillim", group: "Paraja" },
  { key: "investment", label: "Investim shtesë", group: "Paraja" },
  {
    key: "investmentMonth",
    label: "Muaji i investimit",
    group: "Paraja",
    max: 60,
  },
  {
    key: "collectionDelay",
    label: "Vonesa e arkëtimit (muaj)",
    group: "Paraja",
    max: 12,
  },
];

export const EMPTY_ASSUMPTIONS: Assumptions = Object.fromEntries(
  FIELDS.map((f) => [f.key, f.optional ? null : 0]),
) as unknown as Assumptions;

/** Returns a clean copy, or the first problem found. */
export function parseAssumptions(
  input: unknown,
): { value: Assumptions } | { error: string } {
  if (!input || typeof input !== "object")
    return { error: "Mungojnë supozimet." };
  const source = input as Record<string, unknown>;
  const value = {} as Record<string, number | null>;
  for (const f of FIELDS) {
    const raw = source[f.key];
    const empty = raw === null || raw === undefined || raw === "";
    if (empty) {
      if (f.required) return { error: `Plotëso: ${f.label}.` };
      value[f.key] = f.optional ? null : 0;
      continue;
    }
    if (typeof raw !== "number" || !Number.isFinite(raw) || raw < 0)
      return { error: `${f.label} duhet të jetë numër jo negativ.` };
    if (raw > (f.max ?? 1_000_000_000))
      return { error: `${f.label} është shumë i madh.` };
    value[f.key] = raw;
  }
  for (const key of ["marketSize", "maxNewPerMonth", "customersPerEmployee"])
    if (value[key] === 0) value[key] = null;
  value.investmentMonth = Math.round(value.investmentMonth!);
  value.collectionDelay = Math.round(value.collectionDelay!);
  return { value: value as unknown as Assumptions };
}

/** How the other two scenarios differ from the base case, as multipliers. */
export interface Variant {
  newPerMonth: number;
  churn: number;
  price: number;
  cac: number;
}
export type Variants = { conservative: Variant; optimistic: Variant };
export const DEFAULT_VARIANTS: Variants = {
  conservative: { newPerMonth: 0.7, churn: 1.3, price: 1, cac: 1.2 },
  optimistic: { newPerMonth: 1.3, churn: 0.8, price: 1, cac: 0.9 },
};
export const SCENARIO_LABELS = {
  conservative: "Konservativ",
  base: "Bazë",
  optimistic: "Optimist",
} as const;
export type ScenarioKey = keyof typeof SCENARIO_LABELS;

export function applyVariant(a: Assumptions, v: Variant): Assumptions {
  return {
    ...a,
    newPerMonth: a.newPerMonth * v.newPerMonth,
    churn: Math.min(100, a.churn * v.churn),
    price: a.price * v.price,
    cac: a.cac * v.cac,
  };
}

export interface Month {
  month: number;
  customers: number;
  newCustomers: number;
  employees: number;
  revenue: number;
  costs: number;
  marketing: number;
  profit: number;
  cashFlow: number;
  cash: number;
}

export function simulate(a: Assumptions, horizon: number) {
  const months: Month[] = [];
  const revenues: number[] = [];
  let customers = a.startCustomers;
  let employees = a.employees;
  let cash = a.startingCash;
  let lowestCash = cash;
  for (let m = 1; m <= horizon; m++) {
    const demand =
      a.newPerMonth * Math.pow(1 + a.acquisitionGrowth / 100, m - 1);
    const kept = customers * (1 - a.churn / 100);
    let added = Math.min(demand, a.maxNewPerMonth ?? Infinity);
    if (a.marketSize !== null)
      added = Math.min(added, Math.max(0, a.marketSize - kept));
    customers = kept + added;
    // Growth needs people: hire when the team can no longer serve the base.
    if (a.customersPerEmployee)
      employees = Math.max(
        employees,
        Math.ceil(customers / a.customersPerEmployee - 1e-9),
      );
    const revenue = customers * a.price;
    revenues.push(revenue);
    const marketing = a.fixedMarketing + added * a.cac;
    const costs =
      employees * a.salary * (1 + a.employerContribution / 100) +
      marketing +
      a.infraFixed +
      customers * (a.infraPerCustomer + a.aiPerCustomer) +
      (revenue * (a.paymentFee + a.salesCommission)) / 100 +
      a.otherFixed;
    const beforeTax = revenue - costs;
    // Simplification: tax on each profitable month, no loss carry-forward.
    const tax = (Math.max(0, beforeTax) * a.tax) / 100;
    const profit = beforeTax - tax;
    const collected = revenues[m - 1 - a.collectionDelay] ?? 0;
    const cashFlow =
      collected - costs - tax + (m === a.investmentMonth ? a.investment : 0);
    cash += cashFlow;
    lowestCash = Math.min(lowestCash, cash);
    months.push({
      month: m,
      customers,
      newCustomers: added,
      employees,
      revenue,
      costs: costs + tax,
      marketing,
      profit,
      cashFlow,
      cash,
    });
  }
  const last = months[months.length - 1]!;
  // Break-even: the first month after which the business stays profitable.
  let breakEvenMonth: number | null = null;
  for (let i = months.length - 1; i >= 0 && months[i]!.profit >= 0; i--)
    breakEvenMonth = months[i]!.month;
  return {
    months,
    summary: {
      customers: last.customers,
      monthlyRevenue: last.revenue,
      arr: last.revenue * 12,
      totalProfit: months.reduce((s, x) => s + x.profit, 0),
      endCash: last.cash,
      breakEvenMonth,
      /** First month the money runs out. */
      cashOutMonth: months.find((x) => x.cash < 0)?.month ?? null,
      /** Extra money needed so that cash never goes below zero. */
      capitalNeeded: Math.max(0, -lowestCash),
      employees: last.employees,
      marketing: months.reduce((s, x) => s + x.marketing, 0),
      sustainable: last.profit >= 0 && lowestCash >= 0,
    },
  };
}
export type Simulation = ReturnType<typeof simulate>;

const SENSITIVE: (keyof Assumptions)[] = [
  "price",
  "newPerMonth",
  "churn",
  "cac",
  "salary",
  "employees",
  "infraPerCustomer",
  "aiPerCustomer",
  "fixedMarketing",
  "otherFixed",
];

/** Effect on total profit of moving one assumption at a time by ±10%. */
export function sensitivity(a: Assumptions, horizon: number) {
  const profit = (x: Assumptions) => simulate(x, horizon).summary.totalProfit;
  return SENSITIVE.filter((key) => Number(a[key]) > 0)
    .map((key) => {
      const down = profit({ ...a, [key]: Number(a[key]) * 0.9 });
      const up = profit({ ...a, [key]: Number(a[key]) * 1.1 });
      return {
        key,
        label: FIELDS.find((f) => f.key === key)!.label,
        down,
        up,
        swing: Math.abs(up - down),
      };
    })
    .sort((x, y) => y.swing - x.swing);
}

/**
 * Reverse planning: what it takes to have `target` active customers after
 * `months`, keeping every other assumption.
 */
export function reversePlan(a: Assumptions, target: number, months: number) {
  const keep = 1 - a.churn / 100;
  const survivors = a.startCustomers * Math.pow(keep, months);
  const factor =
    keep === 1 ? months : (1 - Math.pow(keep, months)) / (1 - keep);
  const needed = Math.max(0, (target - survivors) / factor);
  const problems: string[] = [];
  if (a.maxNewPerMonth !== null && needed > a.maxNewPerMonth + 1e-9)
    problems.push(
      `Duhen ${Math.ceil(needed)} klientë të rinj në muaj, por kapaciteti është ${a.maxNewPerMonth}.`,
    );
  if (a.marketSize !== null && target > a.marketSize)
    problems.push(`Synimi e kalon madhësinë e tregut (${a.marketSize}).`);
  const run = simulate(
    {
      ...a,
      newPerMonth: needed,
      acquisitionGrowth: 0,
      maxNewPerMonth: null,
      marketSize: null,
    },
    months,
  );
  const last = run.months[run.months.length - 1]!;
  return {
    newPerMonth: needed,
    marketingBudget: run.summary.marketing,
    totalCosts: run.months.reduce((s, x) => s + x.costs, 0),
    employees: last.employees,
    monthlyInfra:
      a.infraFixed + last.customers * (a.infraPerCustomer + a.aiPerCustomer),
    capitalNeeded: run.summary.capitalNeeded,
    problems,
  };
}

/** Costs left at zero are worth pointing out: they flatter the result. */
export function emptyCosts(a: Assumptions): string[] {
  const keys: (keyof Assumptions)[] = [
    "cac",
    "salary",
    "infraFixed",
    "otherFixed",
    "tax",
  ];
  return keys
    .filter((k) => !a[k])
    .map((k) => FIELDS.find((f) => f.key === k)!.label);
}
