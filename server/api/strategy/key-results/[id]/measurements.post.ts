import {
  optionalDate,
  optionalNumber,
  optionalText,
  requiredUuid,
  strategyContext,
  strategyDbError,
} from "../../../../utils/strategy";

/** Key-result owner (or Director) submits a measured value with evidence. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const id = requiredUuid(getRouterParam(event, "id"), "Key Result");
  const body = await readBody(event);
  const value = optionalNumber(body?.value, "Vlera");
  const measuredOn = optionalDate(body?.measuredOn, "Data e matjes");
  if (value === null || !measuredOn)
    throw createError({
      statusCode: 400,
      message: "Vendos vlerën dhe datën e matjes.",
    });
  const { data, error } = await admin.rpc("okr_submit_measurement", {
    p_actor: actor.id,
    p_key_result: id,
    p_value: value,
    p_measured_on: measuredOn,
    p_note: optionalText(body?.evidenceNote, 2000, "Evidenca") as string,
    p_url: optionalText(body?.evidenceUrl, 500, "Lidhja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
