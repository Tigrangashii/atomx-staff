import { STAGES } from "../../../../../shared/utils/finance";
import { financeContext } from "../../../../utils/finance";
import {
  oneOf,
  optionalDate,
  optionalText,
  requiredUuid,
  revisionOf,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("finance_set_stage", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Transaksioni"),
    p_expected_revision: revisionOf(body?.revision),
    p_stage: oneOf(body?.stage, Object.keys(STAGES), "fazën"),
    p_paid_on: optionalDate(body?.paidOn, "Data e pagesës") as string,
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
