import { PHASE_STATUSES } from "../../../../../../shared/utils/lifecycle";
import type { PhaseStatus } from "../../../../../../shared/utils/lifecycle";
import { phaseContext } from "../../../../../utils/lifecycle";
import {
  oneOf,
  optionalText,
  requireDirector,
  revisionOf,
  strategyDbError,
} from "../../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, phaseId } = await phaseContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("lifecycle_set_phase_status", {
    p_actor: actor.id,
    p_phase: phaseId,
    p_expected_revision: revisionOf(body?.revision),
    p_status: oneOf(
      body?.status,
      Object.keys(PHASE_STATUSES) as PhaseStatus[],
      "statusin",
    ),
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
