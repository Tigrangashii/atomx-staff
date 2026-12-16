import {
  byProject,
  financeReport,
  type Currency,
  type Entry,
  type Rate,
} from "../../../shared/utils/finance";
import { todayInBudapest } from "../../../shared/utils/okr";
import { financeContext } from "../../utils/finance";

const LIMIT = 5000;

export default defineEventHandler(async (event) => {
  const { admin } = await financeContext(event);
  const today = todayInBudapest();
  const requested = Number(getQuery(event).year);
  const year =
    Number.isInteger(requested) && requested >= 2000 && requested <= 2100
      ? requested
      : Number(today.slice(0, 4));

  const results = await Promise.all([
    admin
      .from("finance_entries")
      .select("*, payments:finance_payments(id,amount,paid_on,note)")
      .order("entry_date", { ascending: false })
      .limit(LIMIT),
    admin.from("finance_allocations").select("entry_id,project_id,percent"),
    admin
      .from("fx_rates")
      .select("currency,rate_date,eur_per_unit")
      .order("rate_date", { ascending: false }),
    admin.from("finance_budgets").select("*").eq("year", year),
    admin
      .from("finance_cash_balances")
      .select("as_of,amount,currency")
      .order("as_of", { ascending: false })
      .limit(1),
    admin.from("projects").select("id,name,is_active").order("name"),
    admin
      .from("company_profile")
      .select("reporting_currency")
      .eq("id", 1)
      .maybeSingle(),
  ]);
  if (results.some((r) => r.error))
    throw createError({
      statusCode: 503,
      message: "Financat nuk u ngarkuan.",
    });
  const [entries, allocations, rates, budgets, balances, projects, company] =
    results.map((r) => r.data) as any[];
  // A truncated ledger would produce wrong totals, so refuse instead.
  if (entries.length >= LIMIT)
    throw createError({
      statusCode: 503,
      message: "Ka shumë transaksione për t'u përmbledhur saktë.",
    });

  const reporting = (company?.reporting_currency || "EUR") as Currency;
  const list: (Entry & Record<string, unknown>)[] = entries.map((e: any) => ({
    ...e,
    amount: Number(e.amount),
    allocations: allocations
      .filter((a: any) => a.entry_id === e.id)
      .map((a: any) => ({
        project_id: a.project_id,
        percent: Number(a.percent),
      })),
  }));
  const rateList: Rate[] = rates.map((r: any) => ({
    ...r,
    eur_per_unit: Number(r.eur_per_unit),
  }));
  const balance = balances[0]
    ? { ...balances[0], amount: Number(balances[0].amount) }
    : null;

  return {
    year,
    today,
    reporting,
    projects,
    ...financeReport({
      entries: list,
      rates: rateList,
      reporting,
      year,
      today,
      balance,
    }),
    byProject: byProject(list, rateList, reporting, year),
    budgets: budgets.map((b: any) => ({
      project_id: b.project_id,
      amount: Number(b.amount),
      currency: b.currency,
    })),
    rates: rateList.slice(0, 50),
    balance,
    entries: list.filter((e) => String(e.entry_date).startsWith(`${year}-`)),
  };
});
