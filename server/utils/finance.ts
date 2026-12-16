import type { H3Event } from "h3";
import { HORIZONS, parseAssumptions } from "../../shared/utils/simulation";
import {
  CATEGORY_LABELS,
  CURRENCIES,
  STAGES,
} from "../../shared/utils/finance";
import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalText,
  optionalUuid,
  requireDirector,
  requiredUuid,
  strategyContext,
} from "./strategy";

/** Financial data is confidential: Director only. */
export async function financeContext(event: H3Event) {
  const context = await strategyContext(event);
  requireDirector(context.actor);
  return context;
}

export function entryPayload(body: Record<string, unknown> | undefined) {
  const allocations = body?.allocations ?? [];
  if (!Array.isArray(allocations) || allocations.length > 20)
    throw createError({ statusCode: 400, message: "Ndarje e pavlefshme." });
  return {
    kind: oneOf(body?.kind, ["cost", "revenue"] as const, "llojin"),
    category: oneOf(body?.category, Object.keys(CATEGORY_LABELS), "kategorinë"),
    stage:
      body?.stage === undefined
        ? null
        : oneOf(body.stage, Object.keys(STAGES), "fazën"),
    amount: optionalNumber(body?.amount, "Shuma"),
    currency: oneOf(body?.currency, CURRENCIES, "monedhën"),
    entry_date: optionalDate(body?.entryDate, "Data"),
    due_date: optionalDate(body?.dueDate, "Afati"),
    paid_on: optionalDate(body?.paidOn, "Data e pagesës"),
    project_id: optionalUuid(body?.projectId, "Projekti"),
    description: optionalText(body?.description, 500, "Përshkrimi"),
    counterparty: optionalText(body?.counterparty, 200, "Pala"),
    invoice_number: optionalText(body?.invoiceNumber, 80, "Numri i faturës"),
    allocations: allocations.map((a) => ({
      project_id: requiredUuid(a?.projectId, "Projekti"),
      percent: optionalNumber(a?.percent, "Përqindja"),
    })),
  };
}

export function scenarioPayload(body: Record<string, any> | undefined) {
  const parsed = parseAssumptions(body?.assumptions);
  if ("error" in parsed)
    throw createError({ statusCode: 400, message: parsed.error });
  const horizon = Number(body?.horizon);
  if (!(HORIZONS as readonly number[]).includes(horizon))
    throw createError({ statusCode: 400, message: "Zgjidh horizontin." });
  const variant = (key: string) => {
    const source = body?.variants?.[key];
    return Object.fromEntries(
      (["newPerMonth", "churn", "price", "cac"] as const).map((field) => {
        const n = source?.[field];
        if (typeof n !== "number" || !(n >= 0 && n <= 10))
          throw createError({
            statusCode: 400,
            message: "Shumëzuesit e skenarëve duhet të jenë 0 deri 10.",
          });
        return [field, n];
      }),
    );
  };
  return {
    name: optionalText(body?.name, 120, "Emri"),
    project_id: optionalUuid(body?.projectId, "Projekti"),
    currency: oneOf(body?.currency, CURRENCIES, "monedhën"),
    horizon,
    assumptions: parsed.value,
    variants: {
      conservative: variant("conservative"),
      optimistic: variant("optimistic"),
    },
  };
}
