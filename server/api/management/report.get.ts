import type { Currency } from "../../../shared/utils/finance";
import { todayInBudapest } from "../../../shared/utils/okr";
import { monthlyReport, weeklyReport } from "../../../shared/utils/reports";
import { namesOf } from "../../utils/project-access";
import { requireDirector, strategyContext } from "../../utils/strategy";

/** Weekly (?kind=week) or monthly (?kind=month&month=2026-11) report. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const query = getQuery(event);
  const today = todayInBudapest();
  const fail = () =>
    createError({ statusCode: 503, message: "Raporti nuk u ndërtua." });
  const projects = await admin.from("projects").select("id,name");
  if (projects.error) throw fail();

  if (query.kind === "month") {
    const month = String(query.month || today.slice(0, 7));
    if (!/^20\d{2}-(0[1-9]|1[0-2])$/.test(month) || month > today.slice(0, 7))
      throw createError({ statusCode: 400, message: "Muaj i pavlefshëm." });
    const [entries, allocations, rates, company] = await Promise.all([
      admin
        .from("finance_entries")
        .select("*, payments:finance_payments(id,amount,paid_on,note)")
        .limit(5000),
      admin.from("finance_allocations").select("entry_id,project_id,percent"),
      admin.from("fx_rates").select("currency,rate_date,eur_per_unit"),
      admin
        .from("company_profile")
        .select("reporting_currency")
        .eq("id", 1)
        .maybeSingle(),
    ]);
    if (entries.error || allocations.error || rates.error || company.error)
      throw fail();
    return {
      text: monthlyReport({
        today,
        month,
        reporting: ((company.data as any)?.reporting_currency ||
          "EUR") as Currency,
        entries: (entries.data as any[]).map((e) => ({
          ...e,
          amount: Number(e.amount),
          allocations: (allocations.data as any[])
            .filter((a) => a.entry_id === e.id)
            .map((a) => ({
              project_id: a.project_id,
              percent: Number(a.percent),
            })),
        })),
        rates: (rates.data as any[]).map((r) => ({
          ...r,
          eur_per_unit: Number(r.eur_per_unit),
        })),
        projects: projects.data,
      }),
    };
  }

  if (query.kind !== "week")
    throw createError({ statusCode: 400, message: "Zgjidh raportin." });
  const [tasks, milestones, risks, decisions] = await Promise.all([
    admin
      .from("work_items")
      .select(
        "project_id,title,status,assignee_id,due_date,completed_at,blocked_reason",
      )
      .neq("status", "cancelled")
      .limit(3000),
    admin
      .from("milestones")
      .select("project_id,title,status,planned_date,actual_date"),
    admin.from("risks").select("title,created_at"),
    admin.from("management_decisions").select("title,status,decided_on"),
  ]);
  if (tasks.error || milestones.error || risks.error || decisions.error)
    throw fail();
  // The company's calendar day, not the UTC one.
  const day = (at: string | null) =>
    at ? todayInBudapest(new Date(at)) : null;
  return {
    text: weeklyReport({
      today,
      projects: projects.data,
      people: await namesOf(
        admin,
        tasks.data.map((t: any) => t.assignee_id),
      ),
      tasks: (tasks.data as any[]).map((t) => ({
        ...t,
        completed_on: day(t.completed_at),
      })),
      milestones: milestones.data as any[],
      risks: (risks.data as any[]).map((r) => ({
        title: r.title,
        created_on: day(r.created_at)!,
      })),
      decisions: decisions.data as any[],
    }),
  };
});
