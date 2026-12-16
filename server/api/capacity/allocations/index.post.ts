import { capacityContext } from "../../../utils/capacity";
import {
  optionalDate,
  optionalNumber,
  requireDirector,
  requiredUuid,
  strategyDbError,
} from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await capacityContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const percent = optionalNumber(body?.percent, "Përqindja");
  if (percent === null || !Number.isInteger(percent))
    throw createError({
      statusCode: 400,
      message: "Përqindja është 1 deri 100.",
    });
  const { data, error } = await admin.rpc("capacity_add_allocation", {
    p_actor: actor.id,
    p_profile: requiredUuid(body?.profileId, "Punonjësi"),
    p_project: requiredUuid(body?.projectId, "Projekti"),
    p_percent: percent,
    p_from: optionalDate(body?.startsOn, "Fillimi") as string,
    p_to: optionalDate(body?.endsOn, "Mbarimi") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
