import {
  optionalNumber,
  optionalText,
  optionalUuid,
  revisionOf,
  strategyDbError,
} from "../../../../../utils/strategy";
import { workContext } from "../../../../../utils/work";

export default defineEventHandler(async (event) => {
  const { admin, actor, itemId } = await workContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("work_update_progress", {
    p_actor: actor.id,
    p_id: itemId,
    p_expected_revision: revisionOf(body?.revision),
    p_data: {
      actual_hours: optionalNumber(body?.actualHours, "Orët reale"),
      remaining_hours: optionalNumber(body?.remainingHours, "Orët e mbetura"),
      blocked_reason: optionalText(body?.blockedReason, 1000, "Bllokimi"),
      blocker_owner_id: optionalUuid(body?.blockerOwnerId, "Zgjidhësi"),
    },
  });
  if (error) strategyDbError(error);
  return data;
});
