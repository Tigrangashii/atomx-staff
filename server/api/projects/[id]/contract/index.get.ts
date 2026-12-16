import {
  CLIENT_PROJECT_TYPES,
  contractSummary,
} from "../../../../../shared/utils/contract";
import type { Currency, Entry } from "../../../../../shared/utils/finance";
import { todayInBudapest } from "../../../../../shared/utils/okr";
import { projectContext } from "../../../../utils/project-access";

/**
 * Contract money is for the Director only. Everyone else, and projects that are
 * not client work, get `visible: false` and no data.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor, project, projectId } = await projectContext(event);
  const hidden = { visible: false as const };
  if (actor.role !== "owner") return hidden;
  const fail = () =>
    createError({ statusCode: 503, message: "Kontrata nuk u ngarkua." });

  const contract = await admin
    .from("project_contracts")
    .select("*")
    .eq("project_id", projectId)
    .maybeSingle();
  if (contract.error) throw fail();
  if (!contract.data && !CLIENT_PROJECT_TYPES.includes(project.project_type))
    return hidden;
  if (!contract.data)
    return {
      visible: true as const,
      today: todayInBudapest(),
      contract: null,
      changes: [],
      invoices: [],
      summary: null,
    };

  const [changes, entries, allocations, rates, tasks] = await Promise.all([
    admin
      .from("project_change_requests")
      .select("*")
      .eq("project_id", projectId)
      .order("created_at"),
    admin
      .from("finance_entries")
      .select("*, payments:finance_payments(id,amount,paid_on,note)")
      .limit(5000),
    admin.from("finance_allocations").select("entry_id,project_id,percent"),
    admin.from("fx_rates").select("currency,rate_date,eur_per_unit"),
    admin
      .from("work_items")
      .select("actual_hours")
      .eq("project_id", projectId)
      .neq("status", "cancelled")
      .limit(2000),
  ]);
  if (
    changes.error ||
    entries.error ||
    allocations.error ||
    rates.error ||
    tasks.error
  )
    throw fail();

  const ledger = (entries.data as any[]).map((e) => ({
    ...e,
    amount: Number(e.amount),
    allocations: allocations.data
      .filter((a: any) => a.entry_id === e.id)
      .map((a: any) => ({
        project_id: a.project_id,
        percent: Number(a.percent),
      })),
  })) as (Entry & { description: string; invoice_number: string | null })[];
  const num = (v: unknown) => (v === null ? null : Number(v));
  const terms = {
    ...(contract.data as any),
    contract_value: Number((contract.data as any).contract_value),
    currency: (contract.data as any).currency as Currency,
    estimated_hours: num((contract.data as any).estimated_hours),
    estimated_cost: num((contract.data as any).estimated_cost),
  };
  const list = (changes.data as any[]).map((c) => ({
    ...c,
    amount: Number(c.amount),
    extra_hours: num(c.extra_hours),
  }));

  return {
    visible: true as const,
    today: todayInBudapest(),
    contract: terms,
    changes: list,
    invoices: ledger
      .filter(
        (e) =>
          e.kind === "revenue" &&
          e.stage !== "void" &&
          e.project_id === projectId,
      )
      .sort((a, b) => b.entry_date.localeCompare(a.entry_date))
      .map((e) => ({
        id: e.id,
        description: e.description,
        invoice_number: e.invoice_number,
        stage: e.stage,
        amount: e.amount,
        currency: e.currency,
        entry_date: e.entry_date,
        paid_on: e.paid_on,
      })),
    summary: contractSummary({
      projectId,
      contract: terms,
      changes: list,
      entries: ledger,
      rates: (rates.data as any[]).map((r) => ({
        ...r,
        eur_per_unit: Number(r.eur_per_unit),
      })),
      taskHours: (tasks.data as any[]).map((t) => num(t.actual_hours)),
    }),
  };
});
