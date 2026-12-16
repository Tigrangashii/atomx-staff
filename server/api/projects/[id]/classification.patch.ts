import { PROJECT_TYPE_KEYS } from "../../../../shared/utils/project-types";
import { projectContext } from "../../../utils/project-access";
import {
  oneOf,
  requireDirector,
  strategyDbError,
} from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("project_set_type", {
    p_actor: actor.id,
    p_project: projectId,
    p_type: oneOf(body?.projectType, PROJECT_TYPE_KEYS, "llojin e projektit"),
  });
  if (error) strategyDbError(error);
  return data;
});
