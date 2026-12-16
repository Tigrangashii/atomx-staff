import { projectContext } from "../../../../utils/project-access";
import {
  requireDirector,
  requiredUuid,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const { data, error } = await admin.rpc("project_unlink_objective", {
    p_actor: actor.id,
    p_project: projectId,
    p_objective: requiredUuid(
      getRouterParam(event, "objectiveId"),
      "Objektivi",
    ),
  });
  if (error) strategyDbError(error);
  return data;
});
