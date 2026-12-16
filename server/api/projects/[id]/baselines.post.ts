import { projectContext } from "../../../utils/project-access";
import {
  optionalText,
  requireDirector,
  strategyDbError,
} from "../../../utils/strategy";

/** Approve the current roadmap as a new, immutable version. */
export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("roadmap_approve_baseline", {
    p_actor: actor.id,
    p_project: projectId,
    p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
