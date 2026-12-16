import {
  oneOf,
  revisionOf,
  strategyDbError,
} from "../../../../../utils/strategy";
import { workContext } from "../../../../../utils/work";

/** How often the task comes back after it is done; "none" stops it. */
export default defineEventHandler(async (event) => {
  const { admin, actor, itemId } = await workContext(event);
  const body = await readBody(event);
  const repeat = oneOf(
    body?.repeat,
    ["none", "day", "week", "month"] as const,
    "përsëritjen",
  );
  const { data, error } = await admin.rpc("work_set_repeat", {
    p_actor: actor.id,
    p_item: itemId,
    p_expected_revision: revisionOf(body?.revision),
    p_repeat: (repeat === "none" ? null : repeat) as string,
  });
  if (error) strategyDbError(error);
  return data;
});
