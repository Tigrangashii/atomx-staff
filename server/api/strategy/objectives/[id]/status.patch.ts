import {
  oneOf,
  optionalText,
  requireDirector,
  requiredUuid,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../../../utils/strategy";

/** draft→active (approval), active→closed, draft|active→cancelled, closed→active. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const id = requiredUuid(getRouterParam(event, "id"), "Objektivin");
  const body = await readBody(event);
  const { data, error } = await admin.rpc("okr_set_objective_status", {
    p_actor: actor.id,
    p_id: id,
    p_expected_revision: revisionOf(body?.revision),
    p_status: oneOf(
      body?.status,
      ["active", "closed", "cancelled"] as const,
      "statusin",
    ),
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
