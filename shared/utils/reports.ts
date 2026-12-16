/**
 * Weekly management report and monthly financial summary as plain text.
 * No AI: every line is a recorded figure, and a missing one says so.
 */
import {
  byProject,
  CATEGORY_LABELS,
  convertCents,
  cashMoves,
  financeReport,
  formatMoney,
  monthRange,
  previousMonth,
  type Currency,
  type Entry,
  type Rate,
} from "./finance.ts";
import { formatDateSq } from "./okr.ts";
import { periodLabel } from "./roadmap.ts";

export const addDays = (date: string, days: number) =>
  new Date(Date.parse(`${date}T00:00:00Z`) + days * 86_400_000)
    .toISOString()
    .slice(0, 10);

export interface WeekInput {
  today: string;
  projects: { id: string; name: string }[];
  people: Record<string, string>;
  tasks: {
    project_id: string;
    title: string;
    status: string;
    assignee_id: string | null;
    due_date: string | null;
    /** Date part of the completion time. */
    completed_on: string | null;
    blocked_reason: string | null;
  }[];
  milestones: {
    project_id: string;
    title: string;
    status: string;
    planned_date: string | null;
    actual_date: string | null;
  }[];
  risks: { title: string; created_on: string }[];
  decisions: { title: string; status: string; decided_on: string | null }[];
}

const LIMIT = 10;
function section(lines: string[], heading: string, items: string[]) {
  lines.push("", `${heading} (${items.length})`);
  if (!items.length) lines.push("Asgjë.");
  for (const item of items.slice(0, LIMIT)) lines.push(`- ${item}`);
  if (items.length > LIMIT)
    lines.push(`- dhe ${items.length - LIMIT} të tjera`);
}

export function weeklyReport(d: WeekInput): string {
  const from = addDays(d.today, -6);
  const next = addDays(d.today, 7);
  const project = (id: string) =>
    d.projects.find((p) => p.id === id)?.name || "—";
  const person = (id: string | null) => (id && d.people[id]) || "pa përgjegjës";
  const inWeek = (date: string | null) =>
    date !== null && date >= from && date <= d.today;
  const open = d.tasks.filter(
    (t) => t.status !== "done" && t.status !== "cancelled",
  );
  const openMilestones = d.milestones.filter(
    (m) => m.status !== "completed" && m.status !== "cancelled",
  );

  const lines = [
    `Raporti javor, ${formatDateSq(from)} – ${formatDateSq(d.today)}`,
  ];
  section(
    lines,
    "DETYRA TË PËRFUNDUARA",
    d.tasks
      .filter((t) => t.status === "done" && inWeek(t.completed_on))
      .map(
        (t) =>
          `${t.title} (${project(t.project_id)}, ${person(t.assignee_id)})`,
      ),
  );
  section(
    lines,
    "MILESTONE TË ARRITUR",
    d.milestones
      .filter((m) => m.status === "completed" && inWeek(m.actual_date))
      .map((m) => `${m.title} (${project(m.project_id)})`),
  );
  section(lines, "ME VONESË", [
    ...openMilestones
      .filter((m) => m.planned_date && m.planned_date < d.today)
      .map(
        (m) =>
          `Milestone: ${m.title} (${project(m.project_id)}), afati ${formatDateSq(m.planned_date)}`,
      ),
    ...open
      .filter((t) => t.due_date && t.due_date < d.today)
      .map(
        (t) =>
          `${t.title} (${person(t.assignee_id)}), afati ${formatDateSq(t.due_date)}`,
      ),
  ]);
  section(
    lines,
    "TË BLLOKUARA",
    open
      .filter((t) => t.blocked_reason)
      .map((t) => `${t.title}: ${t.blocked_reason}`),
  );
  const soon = (date: string | null) =>
    date !== null && date >= d.today && date <= next;
  section(lines, "AFATET E 7 DITËVE TË ARDHSHME", [
    ...openMilestones
      .filter((m) => soon(m.planned_date))
      .map(
        (m) =>
          `Milestone: ${m.title} (${project(m.project_id)}), ${formatDateSq(m.planned_date)}`,
      ),
    ...open
      .filter((t) => soon(t.due_date))
      .sort((a, b) => a.due_date!.localeCompare(b.due_date!))
      .map(
        (t) =>
          `${t.title} (${person(t.assignee_id)}), ${formatDateSq(t.due_date)}`,
      ),
  ]);
  section(
    lines,
    "RREZIQE TË REJA",
    d.risks.filter((r) => inWeek(r.created_on)).map((r) => r.title),
  );
  section(
    lines,
    "VENDIME TË MARRA",
    d.decisions
      .filter((x) => x.status !== "proposed" && inWeek(x.decided_on))
      .map(
        (x) =>
          `${x.title}: ${x.status === "approved" ? "aprovuar" : "refuzuar"}`,
      ),
  );
  return lines.join("\n");
}

export interface MonthInput {
  today: string;
  /** YYYY-MM */
  month: string;
  reporting: Currency;
  entries: Entry[];
  rates: Rate[];
  projects: { id: string; name: string }[];
}

export function monthlyReport(d: MonthInput): string {
  const money = (v: number | null) => formatMoney(v, d.reporting);
  const figures = (month: string) => {
    const { from, to } = monthRange(month);
    // Nothing recorded is not the same as zero.
    const recorded = d.entries.some(
      (e) =>
        !["void", "planned", "committed"].includes(e.stage) &&
        ((e.entry_date >= from && e.entry_date <= to) ||
          cashMoves(e).some((m) => m.paid_on >= from && m.paid_on <= to)),
    );
    const row = financeReport({
      entries: d.entries,
      rates: d.rates,
      reporting: d.reporting,
      year: Number(month.slice(0, 4)),
      today: d.today,
      balance: null,
    }).months.find((m) => m.month === month)!;
    const paid = d.entries.some(
      (e) =>
        e.stage !== "void" &&
        cashMoves(e).some((m) => m.paid_on >= from && m.paid_on <= to),
    );
    return {
      ...row,
      ...(recorded ? {} : { revenue: null, costs: null, profit: null }),
      cashFlow: paid ? row.cashFlow : null,
    };
  };
  const now = figures(d.month);
  const before = figures(previousMonth(d.month));
  const line = (label: string, a: number | null, b: number | null) =>
    `${label}: ${money(a)} (muaji para: ${money(b)})`;
  const running = d.month === d.today.slice(0, 7);

  const lines = [
    `Përmbledhja financiare, ${periodLabel(d.month)}${running ? " (muaji ende nuk ka mbaruar)" : ""}`,
    "",
    line("Të ardhurat", now.revenue, before.revenue),
    line("Kostot", now.costs, before.costs),
    line("Fitimi", now.profit, before.profit),
    line("Rrjedha e parasë", now.cashFlow, before.cashFlow),
  ];

  const { from, to } = monthRange(d.month);
  const inMonth = d.entries.filter(
    (e) =>
      ["accrued", "invoiced", "paid"].includes(e.stage) &&
      e.entry_date >= from &&
      e.entry_date <= to,
  );

  const categories = new Map<string, number>();
  let missing = 0;
  for (const e of inMonth.filter((x) => x.kind === "cost")) {
    const cents = convertCents(
      e.amount,
      e.currency,
      d.reporting,
      e.entry_date,
      d.rates,
    );
    if (cents === null) missing++;
    else categories.set(e.category, (categories.get(e.category) || 0) + cents);
  }
  lines.push("", "KOSTOT MË TË MËDHA");
  const top = [...categories].sort((a, b) => b[1] - a[1]).slice(0, 5);
  if (!top.length) lines.push("Asnjë kosto e regjistruar.");
  for (const [category, cents] of top)
    lines.push(
      `- ${CATEGORY_LABELS[category] || category}: ${money(cents / 100)}`,
    );

  lines.push("", "SIPAS PROJEKTEVE");
  const rows = byProject(
    inMonth,
    d.rates,
    d.reporting,
    Number(d.month.slice(0, 4)),
  );
  if (!rows.length) lines.push("Asnjë transaksion.");
  for (const r of rows)
    lines.push(
      `- ${d.projects.find((p) => p.id === r.projectId)?.name || "Kompania (pa projekt)"}: të ardhura ${money(r.revenue)}, kosto ${money(r.costs)}`,
    );

  const unpaid = d.entries.filter(
    (e) => e.kind === "revenue" && e.stage === "invoiced",
  );
  let owed: number | null = 0;
  for (const e of unpaid) {
    const cents = convertCents(
      e.amount,
      e.currency,
      d.reporting,
      e.entry_date,
      d.rates,
    );
    owed = owed === null || cents === null ? null : owed + cents;
  }
  lines.push(
    "",
    `Fatura të papaguara sot: ${unpaid.length}${unpaid.length ? `, ${money(owed === null ? null : owed / 100)}` : ""}`,
  );
  if (missing || (now.revenue === null && inMonth.length))
    lines.push("Kujdes: mungojnë kurse këmbimi, disa shuma janë të panjohura.");
  return lines.join("\n");
}
