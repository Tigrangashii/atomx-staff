import {
  optionalText,
  requireDirector,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";
import { keyResultPayload } from "../../utils/strategy-payload";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const payload = keyResultPayload(body);
  if (!payload.objective_id)
    throw createError({ statusCode: 400, message: "Zgjidh objektivin." });
  const { data, error } = await admin.rpc("okr_save_key_result", {
    p_actor: actor.id,
    p_id: null as unknown as string,
    p_expected_revision: 0,
    p_data: payload,
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
