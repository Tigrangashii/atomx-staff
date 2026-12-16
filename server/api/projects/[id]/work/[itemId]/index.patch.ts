import { revisionOf, strategyDbError } from "../../../../../utils/strategy";
import {
  requireTaskManager,
  workContext,
  workPayload,
} from "../../../../../utils/work";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId, itemId } = await workContext(event);
  requireTaskManager(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("work_save_item", {
    p_actor: actor.id,
    p_project: projectId,
    p_id: itemId,
    p_expected_revision: revisionOf(body?.revision),
    p_data: workPayload(body),
  });
  if (error) strategyDbError(error);
  return data;
});
