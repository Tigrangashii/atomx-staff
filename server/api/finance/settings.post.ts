import { CURRENCIES } from "../../../shared/utils/finance";
import { financeContext } from "../../utils/finance";
import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalUuid,
  strategyDbError,
} from "../../utils/strategy";

/** Exchange rate, annual budget or bank balance. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const body = await readBody(event);
  const type = oneOf(
    body?.type,
    ["rate", "budget", "balance"] as const,
    "llojin",
  );
  const currency = oneOf(body?.currency, CURRENCIES, "monedhën");
  const amount = optionalNumber(body?.amount, "Vlera");
  const date = optionalDate(body?.date, "Data") as string;
  const { data, error } =
    type === "rate"
      ? await admin.rpc("finance_save_rate", {
          p_actor: actor.id,
          p_currency: currency,
          p_date: date,
          p_rate: amount as number,
        })
      : type === "budget"
        ? await admin.rpc("finance_save_budget", {
            p_actor: actor.id,
            p_year: optionalNumber(body?.year, "Viti") as number,
            p_project: optionalUuid(body?.projectId, "Projekti") as string,
            p_amount: amount as number,
            p_currency: currency,
          })
        : await admin.rpc("finance_save_balance", {
            p_actor: actor.id,
            p_date: date,
            p_amount: amount as number,
            p_currency: currency,
          });
  if (error) strategyDbError(error);
  return data;
});
