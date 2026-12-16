import {
  milestoneContext,
  milestonePayload,
} from "../../../../../utils/roadmap";
import {
  optionalText,
  requireDirector,
  revisionOf,
  strategyDbError,
} from "../../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId, milestoneId } =
    await milestoneContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("roadmap_save_milestone", {
    p_actor: actor.id,
    p_project: projectId,
    p_id: milestoneId,
    p_expected_revision: revisionOf(body?.revision),
    p_data: milestonePayload(body),
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
