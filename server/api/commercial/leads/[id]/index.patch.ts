import { leadPayload } from "../../../../utils/commercial";
import {
  requiredUuid,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../../../utils/strategy";

/** Director or the person assigned; the database enforces which. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("crm_save_lead", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Kontakti"),
    p_expected_revision: revisionOf(body?.revision),
    p_data: leadPayload(body),
  });
  if (error) strategyDbError(error);
  return data;
});
