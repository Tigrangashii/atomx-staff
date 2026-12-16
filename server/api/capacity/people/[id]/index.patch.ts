import { capacityContext } from "../../../../utils/capacity";
import {
  optionalNumber,
  optionalUuid,
  requiredUuid,
  strategyDbError,
} from "../../../../utils/strategy";

/** Department and weekly schedule. Empty hours mean "unknown". */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await capacityContext(event);
  const body = await readBody(event);
  const days = body?.workDays ?? [];
  if (
    !Array.isArray(days) ||
    days.some((d) => !Number.isInteger(d) || d < 1 || d > 7)
  )
    throw createError({ statusCode: 400, message: "Ditë të pavlefshme." });
  const { data, error } = await admin.rpc("capacity_save_person", {
    p_actor: actor.id,
    p_profile: requiredUuid(getRouterParam(event, "id"), "Punonjësi"),
    p_department: optionalUuid(body?.departmentId, "Departamenti") as string,
    p_weekly_hours: optionalNumber(body?.weeklyHours, "Orët javore") as number,
    p_work_days: days,
  });
  if (error) strategyDbError(error);
  return data;
});
