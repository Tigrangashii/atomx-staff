import {
  requireDirector,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";
import { objectivePayload } from "../../utils/strategy-payload";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const { data, error } = await admin.rpc("okr_save_objective", {
    p_actor: actor.id,
    p_id: null as unknown as string,
    p_expected_revision: 0,
    p_data: objectivePayload(await readBody(event)),
  });
  if (error) strategyDbError(error);
  return data;
});
