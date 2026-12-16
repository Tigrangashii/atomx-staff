import { MILESTONE_STATUSES } from "../../../../../../shared/utils/roadmap";
import type { MilestoneStatus } from "../../../../../../shared/utils/roadmap";
import { milestoneContext } from "../../../../../utils/roadmap";
import {
  oneOf,
  optionalText,
  revisionOf,
  strategyDbError,
} from "../../../../../utils/strategy";

/** Director or milestone owner; the database enforces which changes. */
export default defineEventHandler(async (event) => {
  const { admin, actor, milestoneId } = await milestoneContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("roadmap_set_milestone_status", {
    p_actor: actor.id,
    p_id: milestoneId,
    p_expected_revision: revisionOf(body?.revision),
    p_status: oneOf(
      body?.status,
      Object.keys(MILESTONE_STATUSES) as MilestoneStatus[],
      "statusin",
    ),
    p_note: optionalText(body?.note, 2000, "Shënimi") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
