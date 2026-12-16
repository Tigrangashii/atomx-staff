import { leadPayload } from "../../../utils/commercial";
import {
  requireDirector,
  strategyContext,
  strategyDbError,
} from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const { data, error } = await admin.rpc("crm_save_lead", {
    p_actor: actor.id,
    p_id: null as unknown as string,
    p_expected_revision: 0,
    p_data: leadPayload(await readBody(event)),
  });
  if (error) strategyDbError(error);
  return data;
});
