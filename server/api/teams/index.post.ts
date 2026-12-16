import {
  optionalText,
  optionalUuid,
  requiredUuid,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";

/** Creates a team, or changes or closes one when an id is given. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const body = await readBody(event);
  const members = body?.members ?? [];
  if (!Array.isArray(members) || members.length > 100)
    throw createError({ statusCode: 400, message: "Anëtarë të pavlefshëm." });
  const { data, error } = await admin.rpc("team_save", {
    p_actor: actor.id,
    p_id: optionalUuid(body?.id, "Ekipi") as string,
    p_name: optionalText(body?.name, 120, "Emri i ekipit") as string,
    p_lead: optionalUuid(body?.leadId, "Përgjegjësi") as string,
    p_members: members.map((m) => requiredUuid(m, "Anëtari")),
    p_active: body?.active !== false,
  });
  if (error) strategyDbError(error);
  return data;
});
