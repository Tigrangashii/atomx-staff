import {
  oneOf,
  optionalDate,
  optionalText,
  optionalUuid,
  requireDirector,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";

/** Create (no id) or update (id) a strategy period. Director only. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const startsOn = optionalDate(body?.startsOn, "Data e fillimit");
  const endsOn = optionalDate(body?.endsOn, "Data e mbarimit");
  if (!startsOn || !endsOn)
    throw createError({
      statusCode: 400,
      message: "Vendos datën e fillimit dhe të mbarimit.",
    });
  const { data, error } = await admin.rpc("okr_save_period", {
    p_actor: actor.id,
    p_id: optionalUuid(body?.id, "Periudha") as string,
    p_kind: oneOf(
      body?.kind,
      ["annual", "quarter", "month"] as const,
      "llojin e periudhës",
    ),
    p_label: optionalText(body?.label, 120, "Emri") as string,
    p_starts: startsOn,
    p_ends: endsOn,
    p_parent: optionalUuid(body?.parentId, "Periudha prind") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
