import {
  optionalDate,
  optionalText,
  requireDirector,
  requiredUuid,
  strategyContext,
  strategyDbError,
} from "../../../utils/strategy";

/** End a subscription (a customer leaving). */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("crm_end_subscription", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Abonimi"),
    p_ended: optionalDate(body?.endedOn, "Data") as string,
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
