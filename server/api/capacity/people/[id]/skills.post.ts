import { capacityContext } from "../../../../utils/capacity";
import {
  optionalNumber,
  optionalText,
  requiredUuid,
  strategyDbError,
} from "../../../../utils/strategy";

/** Add or change a skill; level null removes it. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await capacityContext(event);
  const body = await readBody(event);
  const level = optionalNumber(body?.level, "Niveli");
  if (level !== null && !Number.isInteger(level))
    throw createError({ statusCode: 400, message: "Niveli është 1 deri 5." });
  const { data, error } = await admin.rpc("capacity_set_skill", {
    p_actor: actor.id,
    p_profile: requiredUuid(getRouterParam(event, "id"), "Punonjësi"),
    p_skill: optionalText(body?.name, 80, "Aftësia") as string,
    p_level: level as number,
  });
  if (error) strategyDbError(error);
  return data;
});
