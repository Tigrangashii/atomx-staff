import {
  requiredUuid,
  strategyDbError,
} from "../../../../../../utils/strategy";
import { workContext } from "../../../../../../utils/work";

export default defineEventHandler(async (event) => {
  const { admin, actor, itemId } = await workContext(event);
  const body = await readBody(event);
  if (typeof body?.met !== "boolean")
    throw createError({ statusCode: 400, message: "Zgjidh gjendjen." });
  const { data, error } = await admin.rpc("work_set_criterion", {
    p_actor: actor.id,
    p_item: itemId,
    p_criterion: requiredUuid(getRouterParam(event, "criterionId"), "Kriteri"),
    p_title: null as unknown as string,
    p_mandatory: null as unknown as boolean,
    p_met: body.met,
  });
  if (error) strategyDbError(error);
  return data;
});
