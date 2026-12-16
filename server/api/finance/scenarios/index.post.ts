import { financeContext, scenarioPayload } from "../../../utils/finance";
import {
  optionalUuid,
  revisionOf,
  strategyDbError,
} from "../../../utils/strategy";

/** Create (no id) or update a scenario. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const body = await readBody(event);
  const id = optionalUuid(body?.id, "Skenari");
  const { data, error } = await admin.rpc("finance_save_scenario", {
    p_actor: actor.id,
    p_id: id as string,
    p_expected_revision: id ? revisionOf(body?.revision) : 0,
    p_data: scenarioPayload(body),
  });
  if (error) strategyDbError(error);
  return data;
});
