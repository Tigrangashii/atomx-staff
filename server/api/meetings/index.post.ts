import {
  optionalDate,
  optionalNumber,
  optionalText,
  optionalUuid,
  requiredUuid,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";

/** Creates a meeting, or changes one when an id is given. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const body = await readBody(event);
  const id = optionalUuid(body?.id, "Takimi");
  const time = String(body?.time || "");
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(time))
    throw createError({ statusCode: 400, message: "Vendos orën." });
  const participants = body?.participants;
  if (!Array.isArray(participants) || participants.length > 100)
    throw createError({ statusCode: 400, message: "Zgjidh pjesëmarrësit." });
  const duration = optionalNumber(body?.duration, "Kohëzgjatja");
  if (duration !== null && !Number.isInteger(duration))
    throw createError({
      statusCode: 400,
      message: "Kohëzgjatje e pavlefshme.",
    });
  const { data, error } = await admin.rpc("meeting_save", {
    p_actor: actor.id,
    p_id: id as string,
    p_expected_revision: id ? revisionOf(body?.revision) : 0,
    p_data: {
      title: optionalText(body?.title, 160, "Titulli"),
      date: optionalDate(body?.date, "Data"),
      time,
      duration,
      place: optionalText(body?.place, 500, "Vendi"),
      notes: optionalText(body?.notes, 2000, "Shënimet"),
      participants: participants.map((p) => requiredUuid(p, "Pjesëmarrësi")),
    },
  });
  if (error) strategyDbError(error);
  return data;
});
