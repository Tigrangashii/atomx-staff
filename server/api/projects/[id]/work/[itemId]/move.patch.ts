import { WORK_STATUSES } from "../../../../../../shared/utils/work";
import type { WorkStatus } from "../../../../../../shared/utils/work";
import {
  oneOf,
  optionalText,
  revisionOf,
  strategyDbError,
} from "../../../../../utils/strategy";
import { workContext } from "../../../../../utils/work";

/** The database decides who may make which move. */
export default defineEventHandler(async (event) => {
  const { admin, actor, itemId } = await workContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("work_move_item", {
    p_actor: actor.id,
    p_id: itemId,
    p_expected_revision: revisionOf(body?.revision),
    p_status: oneOf(
      body?.status,
      Object.keys(WORK_STATUSES) as WorkStatus[],
      "statusin",
    ),
    p_note: optionalText(body?.note, 2000, "Shënimi") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
