import {
  optionalNumber,
  optionalText,
  requiredUuid,
  requireDirector,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";

/** A skill a project needs; an empty level removes the need. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const level = optionalNumber(body?.level, "Niveli");
  if (level !== null && !Number.isInteger(level))
    throw createError({ statusCode: 400, message: "Niveli është 1 deri 5." });
  const { data, error } = await admin.rpc("capacity_set_skill_need", {
    p_actor: actor.id,
    p_project: requiredUuid(body?.projectId, "Projekti"),
    p_skill: optionalText(body?.skill, 80, "Aftësia") as string,
    p_level: level as number,
  });
  if (error) strategyDbError(error);
  return data;
});
