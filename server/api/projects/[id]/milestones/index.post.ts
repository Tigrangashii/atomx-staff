import { projectContext } from "../../../../utils/project-access";
import { milestonePayload } from "../../../../utils/roadmap";
import {
  optionalText,
  requireDirector,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("roadmap_save_milestone", {
    p_actor: actor.id,
    p_project: projectId,
    p_id: null as unknown as string,
    p_expected_revision: 0,
    p_data: milestonePayload(body),
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
