import { financeContext } from "../../../utils/finance";
import {
  optionalText,
  requiredUuid,
  strategyDbError,
} from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("finance_remove_payment", {
    p_actor: actor.id,
    p_payment: requiredUuid(getRouterParam(event, "id"), "Pagesa"),
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
