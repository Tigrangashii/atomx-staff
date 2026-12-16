import { entryPayload, financeContext } from "../../../../utils/finance";
import {
  optionalText,
  requiredUuid,
  revisionOf,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("finance_save_entry", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Transaksioni"),
    p_expected_revision: revisionOf(body?.revision),
    p_data: entryPayload(body),
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
