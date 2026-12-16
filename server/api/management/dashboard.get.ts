import { personLoad } from "../../../shared/utils/capacity";
import { salesMetrics } from "../../../shared/utils/commercial";
import {
  budgetUse,
  byProject,
  convertCents,
  financeReport,
  type Currency,
  type Entry,
  type Rate,
} from "../../../shared/utils/finance";
import {
  isActiveRisk,
  priorities,
  projectHealth,
  riskLevel,
} from "../../../shared/utils/management";
import {
  elapsedShare,
  keyResultProgress,
  latestVerified,
  objectiveHealth,
  objectiveProgress,
  todayInBudapest,
} from "../../../shared/utils/okr";
import { daysBetween } from "../../../shared/utils/roadmap";
import { isWorkOverdue } from "../../../shared/utils/work";
import { requireDirector, strategyContext } from "../../utils/strategy";

/**
 * One screen for the Director. Every number comes from the modules' own
 * records and reuses their formulas; nothing is stored or estimated here.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const today = todayInBudapest();
  const year = Number(today.slice(0, 4));

  const results = await Promise.all([
    admin
      .from("projects")
      .select("id,name")
      .eq("is_active", true)
      .order("name"),
    admin.from("profiles").select("id,full_name").eq("is_active", true),
    admin.from("strategy_periods").select("id,kind,starts_on,ends_on"),
    admin.from("objectives").select("*").eq("status", "active"),
    admin.from("key_results").select("*").eq("status", "active"),
    admin.from("key_result_measurements").select("*"),
    admin
      .from("milestones")
      .select("id,project_id,title,planned_date,status")
      .not("status", "in", "(completed,cancelled)")
      .order("planned_date"),
    admin
      .from("work_items")
      .select(
        "id,project_id,title,status,priority,due_date,blocked_reason,assignee_id,reviewer_id,remaining_hours,estimated_hours,planned_start",
      )
      .not("status", "in", "(done,cancelled)")
      .limit(2000),
    admin.from("risks").select("*"),
    admin.from("management_decisions").select("id,status"),
    admin
      .from("finance_entries")
      .select("*, payments:finance_payments(id,amount,paid_on,note)")
      .limit(5000),
    admin.from("finance_allocations").select("entry_id,project_id,percent"),
    admin.from("fx_rates").select("currency,rate_date,eur_per_unit"),
    admin.from("finance_budgets").select("*").eq("year", year),
    admin
      .from("finance_cash_balances")
      .select("as_of,amount,currency")
      .order("as_of", { ascending: false })
      .limit(1),
    admin
      .from("company_profile")
      .select("reporting_currency")
      .eq("id", 1)
      .maybeSingle(),
    admin.from("crm_subscriptions").select("*"),
    admin.from("crm_customers").select("id,since,campaign_id"),
    admin.from("crm_campaigns").select("id,spend,currency,starts_on"),
    admin.from("crm_leads").select("stage"),
    admin.from("work_schedules").select("profile_id,weekly_hours,work_days"),
    admin.from("allocations").select("profile_id,percent,starts_on,ends_on"),
    admin.from("official_holidays").select("holiday_date"),
    admin
      .from("leave_requests")
      .select("employee_id,start_date,end_date,status"),
  ]);
  if (results.some((r) => r.error))
    throw createError({ statusCode: 503, message: "Paneli nuk u ngarkua." });
  const [
    projects,
    people,
    periods,
    objectives,
    keyResults,
    measurements,
    milestones,
    tasks,
    risks,
    decisions,
    entries,
    entryAllocations,
    rates,
    budgets,
    balances,
    company,
    subscriptions,
    customers,
    campaigns,
    leads,
    schedules,
    allocations,
    holidays,
    leaves,
  ] = results.map((r) => r.data) as any[];

  const names: Record<string, string> = Object.fromEntries(
    people.map((p: any) => [p.id, p.full_name || "Pa emër"]),
  );
  const projectName = (id: string) =>
    projects.find((p: any) => p.id === id)?.name || "—";
  const reporting = (company?.reporting_currency || "EUR") as Currency;
  const rateList: Rate[] = rates.map((r: any) => ({
    ...r,
    eur_per_unit: Number(r.eur_per_unit),
  }));

  // ------------------------------------------------------------- strategy
  const goals = objectives.map((o: any) => {
    const krs = keyResults
      .filter((k: any) => k.objective_id === o.id)
      .map((kr: any) => {
        const latest = latestVerified(
          measurements.filter((m: any) => m.key_result_id === kr.id),
        );
        return {
          kr: { ...kr, weight: Number(kr.weight) },
          progress: keyResultProgress(kr, latest ? Number(latest.value) : null),
        };
      });
    const summary = objectiveProgress(krs);
    const period = periods.find((p: any) => p.id === o.period_id);
    return {
      id: o.id as string,
      title: o.title as string,
      level: o.level as string,
      owner: names[o.owner_id] || "—",
      progress: summary.progress,
      health: period
        ? objectiveHealth(
            summary.progress,
            elapsedShare(period.starts_on, period.ends_on, today),
          )
        : "no_data",
    };
  });

  // ------------------------------------------------------------- finance
  const ledger: Entry[] = entries.map((e: any) => ({
    ...e,
    amount: Number(e.amount),
    allocations: entryAllocations
      .filter((a: any) => a.entry_id === e.id)
      .map((a: any) => ({
        project_id: a.project_id,
        percent: Number(a.percent),
      })),
  }));
  const balance = balances[0]
    ? { ...balances[0], amount: Number(balances[0].amount) }
    : null;
  const finance = financeReport({
    entries: ledger,
    rates: rateList,
    reporting,
    year,
    today,
    balance,
  });
  const perProject = byProject(ledger, rateList, reporting, year);
  const metric = (key: string) =>
    finance.metrics.find((m) => m.key === key)?.value ?? null;

  const sales = salesMetrics({
    subscriptions: subscriptions.map((s: any) => ({
      ...s,
      price_monthly: Number(s.price_monthly),
    })),
    customers,
    campaigns: campaigns.map((c: any) => ({
      ...c,
      spend: c.spend === null ? null : Number(c.spend),
    })),
    rates: rateList,
    reporting,
    today,
  });

  // ------------------------------------------------------------- projects
  const activeRisks = risks.filter((r: any) => isActiveRisk(r.status));
  const critical = activeRisks.filter(
    (r: any) => riskLevel(r.probability, r.impact).level === "critical",
  );
  const lateMilestones = milestones.filter(
    (m: any) => m.planned_date && m.planned_date < today,
  );
  const blocked = tasks.filter((t: any) => t.blocked_reason);
  const portfolio = projects.map((p: any) => {
    const money = perProject.find((x) => x.projectId === p.id);
    const budget = budgets.find((b: any) => b.project_id === p.id);
    const cents = budget
      ? convertCents(
          Number(budget.amount),
          budget.currency,
          reporting,
          today,
          rateList,
        )
      : null;
    const use = budgetUse(
      cents === null ? null : cents / 100,
      money ? money.costs : 0,
      money ? money.committed : 0,
    );
    const own = tasks.filter((t: any) => t.project_id === p.id);
    const next = milestones.find(
      (m: any) => m.project_id === p.id && m.planned_date >= today,
    );
    return {
      id: p.id as string,
      name: p.name as string,
      ...projectHealth({
        overdueMilestones: lateMilestones.filter(
          (m: any) => m.project_id === p.id,
        ).length,
        blockedTasks: own.filter((t: any) => t.blocked_reason).length,
        overdueTasks: own.filter((t: any) => isWorkOverdue(t, today)).length,
        criticalRisks: critical.filter((r: any) => r.project_id === p.id)
          .length,
        budgetShare: use?.share ?? null,
      }),
      revenue: money ? money.revenue : null,
      costs: money ? money.costs : null,
      budgetShare: use?.share ?? null,
      nextMilestone: next
        ? { title: next.title as string, date: next.planned_date as string }
        : null,
    };
  });

  // ------------------------------------------------------------- people
  const overloaded = schedules
    .filter((s: any) => {
      const load = personLoad({
        today,
        weeks: 1,
        schedule: {
          weekly_hours: Number(s.weekly_hours),
          work_days: s.work_days,
        },
        holidays: holidays.map((h: any) => h.holiday_date),
        leaves: leaves
          .filter(
            (l: any) =>
              l.employee_id === s.profile_id && l.status === "approved",
          )
          .map((l: any) => ({ start: l.start_date, end: l.end_date })),
        allocations: allocations.filter(
          (a: any) => a.profile_id === s.profile_id,
        ),
        tasks: tasks
          .filter((t: any) => t.assignee_id === s.profile_id)
          .map((t: any) => ({
            ...t,
            remaining_hours:
              t.remaining_hours === null ? null : Number(t.remaining_hours),
            estimated_hours:
              t.estimated_hours === null ? null : Number(t.estimated_hours),
          })),
      });
      return load.weeks[0]!.state === "over";
    })
    .map((s: any) => names[s.profile_id] || "—");

  const approvals = {
    decisions: decisions.filter((d: any) => d.status === "proposed").length,
    measurements: measurements.filter((m: any) => m.status === "submitted")
      .length,
    reviews: tasks.filter(
      (t: any) => t.reviewer_id === actor.id && t.status === "review",
    ).length,
    leaves: leaves.filter((l: any) => l.status === "pending").length,
  };
  const open = leads.filter(
    (l: any) => !["won", "lost"].includes(l.stage),
  ).length;

  return {
    today,
    reporting,
    money: {
      revenue: metric("revenue"),
      profit: metric("operating_profit"),
      runway: metric("runway"),
      cash: finance.cash,
      missingRates: finance.missingRates,
    },
    sales: {
      mrr: sales.find((m) => m.key === "mrr")?.value ?? null,
      customers: sales.find((m) => m.key === "customers")?.value ?? null,
      openLeads: open,
    },
    goals,
    portfolio,
    approvals,
    risks: { active: activeRisks.length, critical: critical.length },
    priorities: priorities({
      runwayMonths: metric("runway"),
      criticalRisks: critical.map((r: any) => ({
        title: r.title,
        owner: names[r.owner_id] || "—",
      })),
      overdueMilestones: lateMilestones.map((m: any) => ({
        title: m.title,
        project: projectName(m.project_id),
        projectId: m.project_id,
        days: daysBetween(m.planned_date, today),
      })),
      blockedTasks: blocked.map((t: any) => ({
        id: t.id,
        title: t.title,
        reason: t.blocked_reason,
        projectId: t.project_id,
      })),
      pendingDecisions: approvals.decisions,
      pendingMeasurements: approvals.measurements,
      reviews: approvals.reviews,
      offTrackObjectives: goals
        .filter((g: any) => g.health === "off_track")
        .map((g: any) => g.title),
      overloaded,
      overdueReviews: activeRisks
        .filter((r: any) => r.review_on && r.review_on < today)
        .map((r: any) => ({
          title: r.title,
          owner: names[r.owner_id] || "—",
          days: daysBetween(r.review_on, today),
        })),
    }),
  };
});
