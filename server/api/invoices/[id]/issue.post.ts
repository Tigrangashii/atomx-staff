import { financeContext } from "../../../utils/finance";
import {
  requiredUuid,
  revisionOf,
  strategyDbError,
} from "../../../utils/strategy";

/** Gives the draft its number and adds it to the finance ledger. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("invoice_issue", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Fatura"),
    p_expected_revision: revisionOf(body?.revision),
  });
  if (error) strategyDbError(error);
  return data;
});
