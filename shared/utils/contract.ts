/**
 * What a client contract is worth, what has been billed and what has arrived.
 * The four money figures are kept apart: contracted, recognised, invoiced,
 * collected. Invoices and payments come from the finance ledger.
 */
import {
  cashMoves,
  convertCents,
  type Currency,
  type Entry,
  type Rate,
} from "./finance.ts";

export const CLIENT_PROJECT_TYPES = ["client_software", "maintenance_support"];

export interface ContractTerms {
  contract_value: number;
  currency: Currency;
  estimated_hours: number | null;
  estimated_cost: number | null;
}
export interface ChangeRequest {
  amount: number;
  extra_hours: number | null;
  status: "proposed" | "approved" | "rejected";
}

export function contractSummary(input: {
  projectId: string;
  contract: ContractTerms;
  changes: ChangeRequest[];
  entries: Entry[];
  rates: Rate[];
  /** Actual hours recorded on the project's tasks; null entries are unrecorded. */
  taskHours: (number | null)[];
}) {
  const { contract, projectId } = input;
  const cents = (n: number) => Math.round(n * 100);
  const approved = input.changes.filter((c) => c.status === "approved");
  const contracted =
    cents(contract.contract_value) +
    approved.reduce((s, c) => s + cents(c.amount), 0);

  let recognised = 0;
  let invoiced = 0;
  let collected = 0;
  let costs = 0;
  let missingRates = 0;
  for (const e of input.entries) {
    if (e.stage === "void") continue;
    // A shared cost counts only with this project's percentage.
    const share = e.allocations.length
      ? (e.allocations.find((a) => a.project_id === projectId)?.percent ?? 0) /
        100
      : e.project_id === projectId
        ? 1
        : 0;
    if (!share || !["accrued", "invoiced", "paid"].includes(e.stage)) continue;
    const value = convertCents(
      e.amount,
      e.currency,
      contract.currency,
      e.entry_date,
      input.rates,
    );
    if (value === null) {
      missingRates++;
      continue;
    }
    const part = Math.round(value * share);
    if (e.kind === "cost") {
      costs += part;
      continue;
    }
    recognised += part;
    if (e.stage === "invoiced" || e.stage === "paid") invoiced += part;
    if (e.stage === "paid") collected += part;
    else if (e.stage === "invoiced")
      // Part payments, at the same rate as the invoice they belong to.
      for (const move of cashMoves(e))
        collected += Math.round(
          (convertCents(
            move.amount,
            e.currency,
            contract.currency,
            e.entry_date,
            input.rates,
          ) ?? 0) * share,
        );
  }

  // With a rate missing the totals would be too low, so they are unknown.
  const known = (n: number) => (missingRates ? null : n / 100);
  const recorded = input.taskHours.filter((h): h is number => h !== null);
  const estimatedHours =
    contract.estimated_hours === null
      ? null
      : contract.estimated_hours +
        approved.reduce((s, c) => s + (c.extra_hours ?? 0), 0);

  return {
    contracted: contracted / 100,
    approvedChanges: (contracted - cents(contract.contract_value)) / 100,
    pendingChanges:
      input.changes
        .filter((c) => c.status === "proposed")
        .reduce((s, c) => s + cents(c.amount), 0) / 100,
    recognised: known(recognised),
    invoiced: known(invoiced),
    collected: known(collected),
    outstanding: known(invoiced - collected),
    toInvoice: known(contracted - invoiced),
    actualCosts: known(costs),
    estimatedCost: contract.estimated_cost,
    /** If the estimate holds. */
    expectedProfit:
      contract.estimated_cost === null
        ? null
        : (contracted - cents(contract.estimated_cost)) / 100,
    /** So far: revenue earned minus costs incurred. */
    profitToDate: known(recognised - costs),
    estimatedHours,
    actualHours: recorded.length
      ? Math.round(recorded.reduce((s, h) => s + h, 0) * 100) / 100
      : null,
    missingRates,
  };
}
export type ContractSummary = ReturnType<typeof contractSummary>;
