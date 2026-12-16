import {
  requiredUuid,
  strategyDbError,
} from "../../../../../../utils/strategy";
import { workContext } from "../../../../../../utils/work";

export default defineEventHandler(async (event) => {
  const { admin, actor, itemId } = await workContext(event);
  const { data, error } = await admin.rpc("work_remove_attachment", {
    p_actor: actor.id,
    p_item: itemId,
    p_id: requiredUuid(getRouterParam(event, "attachmentId"), "Skedari"),
  });
  if (error) strategyDbError(error);
  const removed = await admin.storage
    .from("work-attachments")
    .remove([(data as unknown as { storage_path: string }).storage_path]);
  // The record is gone either way; a leftover object is not reachable.
  if (removed.error) console.error("attachment object not removed");
  return { ok: true };
});
