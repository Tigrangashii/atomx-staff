import { financeContext } from "../../../utils/finance";
import { requiredUuid, strategyDbError } from "../../../utils/strategy";

/** Archives; the history stays. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const { data, error } = await admin.rpc("finance_archive_scenario", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Skenari"),
  });
  if (error) strategyDbError(error);
  return data;
});
