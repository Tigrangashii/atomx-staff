import { financeContext } from "../../../../utils/finance";
import {
  optionalDate,
  optionalNumber,
  optionalText,
  requiredUuid,
  revisionOf,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("finance_add_payment", {
    p_actor: actor.id,
    p_entry: requiredUuid(getRouterParam(event, "id"), "Transaksioni"),
    p_expected_revision: revisionOf(body?.revision),
    p_amount: optionalNumber(body?.amount, "Shuma") as number,
    p_paid_on: optionalDate(body?.paidOn, "Data e pagesës") as string,
    p_note: optionalText(body?.note, 300, "Shënimi") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
