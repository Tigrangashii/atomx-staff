import {
  requireDirector,
  requiredUuid,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../../utils/strategy";
import { objectivePayload } from "../../../utils/strategy-payload";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const id = requiredUuid(getRouterParam(event, "id"), "Objektivin");
  const body = await readBody(event);
  const { data, error } = await admin.rpc("okr_save_objective", {
    p_actor: actor.id,
    p_id: id,
    p_expected_revision: revisionOf(body?.revision),
    p_data: objectivePayload(body),
  });
  if (error) strategyDbError(error);
  return data;
});
