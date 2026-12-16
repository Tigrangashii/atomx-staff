import { financeContext } from "../../utils/finance";
import { requiredUuid, strategyDbError } from "../../utils/strategy";

/** Only a draft can be deleted; an issued invoice is cancelled instead. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const { data, error } = await admin.rpc("invoice_delete_draft", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Fatura"),
  });
  if (error) strategyDbError(error);
  return data;
});
