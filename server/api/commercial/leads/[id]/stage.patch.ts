import { LEAD_STAGES } from "../../../../../shared/utils/commercial";
import {
  oneOf,
  optionalText,
  requiredUuid,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("crm_set_lead_stage", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Kontakti"),
    p_expected_revision: revisionOf(body?.revision),
    p_stage: oneOf(body?.stage, Object.keys(LEAD_STAGES), "fazën"),
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
