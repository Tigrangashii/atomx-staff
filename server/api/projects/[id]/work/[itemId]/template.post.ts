import {
  requireDirector,
  strategyDbError,
} from "../../../../../utils/strategy";
import { workContext } from "../../../../../utils/work";

/** Save this task (title, description, criteria) for reuse. */
export default defineEventHandler(async (event) => {
  const { admin, actor, itemId } = await workContext(event);
  requireDirector(actor);
  const { data, error } = await admin.rpc("work_save_template", {
    p_actor: actor.id,
    p_item: itemId,
  });
  if (error) strategyDbError(error);
  return data;
});
