import {
  optionalText,
  requireDirector,
  requiredUuid,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("okr_set_dependencies", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Objektivin"),
    p_expected_revision: revisionOf(body?.revision),
    p_text: optionalText(body?.text, 1000, "Varësitë") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
