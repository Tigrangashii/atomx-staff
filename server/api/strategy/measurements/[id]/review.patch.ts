import {
  oneOf,
  optionalText,
  requireDirector,
  requiredUuid,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../../../utils/strategy";

/** Director verifies or rejects (with reason) a submitted measurement. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const id = requiredUuid(getRouterParam(event, "id"), "Matjen");
  const body = await readBody(event);
  const { data, error } = await admin.rpc("okr_review_measurement", {
    p_actor: actor.id,
    p_id: id,
    p_expected_revision: revisionOf(body?.revision),
    p_action: oneOf(body?.action, ["verify", "reject"] as const, "veprimin"),
    p_note: optionalText(body?.note, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
