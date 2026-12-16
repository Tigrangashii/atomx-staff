import {
  optionalText,
  requiredUuid,
  requireDirector,
  strategyContext,
  strategyDbError,
} from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  if (typeof body?.done !== "boolean")
    throw createError({ statusCode: 400, message: "Zgjidh gjendjen." });
  const { data, error } = await admin.rpc("crm_set_customer_item", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Rekordi"),
    p_done: body.done,
    p_resolution: optionalText(body?.resolution, 1000, "Zgjidhja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
