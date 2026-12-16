import { entryPayload, financeContext } from "../../../utils/finance";
import { strategyDbError } from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const { data, error } = await admin.rpc("finance_save_entry", {
    p_actor: actor.id,
    p_id: null as unknown as string,
    p_expected_revision: 0,
    p_data: entryPayload(await readBody(event)),
    p_reason: null as unknown as string,
  });
  if (error) strategyDbError(error);
  return data;
});
