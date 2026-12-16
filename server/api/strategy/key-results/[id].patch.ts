import {
  optionalText,
  requireDirector,
  requiredUuid,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../../utils/strategy";
import { keyResultPayload } from "../../../utils/strategy-payload";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const id = requiredUuid(getRouterParam(event, "id"), "Key Result");
  const body = await readBody(event);
  const { data, error } = await admin.rpc("okr_save_key_result", {
    p_actor: actor.id,
    p_id: id,
    p_expected_revision: revisionOf(body?.revision),
    p_data: keyResultPayload(body),
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
