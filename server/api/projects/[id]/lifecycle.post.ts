import { projectContext } from "../../../utils/project-access";
import {
  requireDirector,
  requiredUuid,
  strategyDbError,
} from "../../../utils/strategy";

/** Create the project's phases from a template. */
export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("lifecycle_apply_template", {
    p_actor: actor.id,
    p_project: projectId,
    p_template: requiredUuid(body?.templateId, "Shablloni"),
  });
  if (error) strategyDbError(error);
  return data;
});
