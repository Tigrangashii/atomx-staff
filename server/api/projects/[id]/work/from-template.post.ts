import { projectContext } from "../../../../utils/project-access";
import {
  requiredUuid,
  requireDirector,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("work_create_from_template", {
    p_actor: actor.id,
    p_project: projectId,
    p_template: requiredUuid(body?.templateId, "Shablloni"),
  });
  if (error) strategyDbError(error);
  return data;
});
