import { capacityContext } from "../../../utils/capacity";
import {
  requireDirector,
  requiredUuid,
  strategyDbError,
} from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await capacityContext(event);
  requireDirector(actor);
  const { data, error } = await admin.rpc("capacity_remove_allocation", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Alokimi"),
  });
  if (error) strategyDbError(error);
  return data;
});
