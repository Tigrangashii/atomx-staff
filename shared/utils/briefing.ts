/**
 * The daily summary as plain text, written from the Director's panel data.
 * No AI involved: every sentence is a recorded figure.
 */
import { formatMoney } from "./finance.ts";
import { HEALTH_NAMES, type Health, type Priority } from "./management.ts";
import { formatDateSq, formatPercent } from "./okr.ts";

export interface BriefingInput {
  today: string;
  reporting: string;
  money: {
    revenue: number | null;
    profit: number | null;
    runway: number | null;
  };
  sales: { mrr: number | null; customers: number | null; openLeads: number };
  portfolio: { name: string; health: Health; reasons: string[] }[];
  goals: { title: string; progress: number | null }[];
  priorities: Priority[];
}

export function briefing(d: BriefingInput): string {
  const money = (v: number | null) => formatMoney(v, d.reporting);
  const lines = [`Përmbledhja e ditës, ${formatDateSq(d.today)}`, ""];
  lines.push("ÇFARË KËRKON VËMENDJE");
  if (d.priorities.length)
    d.priorities
      .slice(0, 7)
      .forEach((p, i) => lines.push(`${i + 1}. ${p.title} (${p.detail})`));
  else lines.push("Asgjë urgjente.");
  lines.push("", "PARATË");
  lines.push(`Të ardhurat këtë vit: ${money(d.money.revenue)}`);
  lines.push(`Fitimi operativ: ${money(d.money.profit)}`);
  lines.push(
    `Paraja mjafton për: ${d.money.runway === null ? "e panjohur" : `${d.money.runway} muaj`}`,
  );
  lines.push(
    `Abonime në muaj: ${money(d.sales.mrr)}, ${d.sales.customers ?? 0} klientë, ${d.sales.openLeads} kontakte të hapura`,
  );
  lines.push("", "PROJEKTET");
  for (const p of d.portfolio)
    lines.push(
      `- ${p.name}: ${HEALTH_NAMES[p.health]}${p.reasons.length ? ` (${p.reasons.join(", ")})` : ""}`,
    );
  if (d.goals.length) {
    lines.push("", "OBJEKTIVAT");
    for (const g of d.goals)
      lines.push(`- ${g.title}: ${formatPercent(g.progress)}`);
  }
  return lines.join("\n");
}
