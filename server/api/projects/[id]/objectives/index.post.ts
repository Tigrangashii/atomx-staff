import { projectContext } from "../../../../utils/project-access";
import {
  optionalText,
  requireDirector,
  requiredUuid,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("project_link_objective", {
    p_actor: actor.id,
    p_project: projectId,
    p_objective: requiredUuid(body?.objectiveId, "Objektivi"),
    p_note: optionalText(body?.note, 1000, "Shënimi") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
