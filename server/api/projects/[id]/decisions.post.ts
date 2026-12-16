import { PROJECT_DECISIONS } from "../../../../shared/utils/lifecycle";
import type { ProjectDecision } from "../../../../shared/utils/lifecycle";
import { projectContext } from "../../../utils/project-access";
import {
  oneOf,
  optionalText,
  requireDirector,
  strategyDbError,
} from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("lifecycle_decide", {
    p_actor: actor.id,
    p_project: projectId,
    p_decision: oneOf(
      body?.decision,
      Object.keys(PROJECT_DECISIONS) as ProjectDecision[],
      "vendimin",
    ),
    p_reason: optionalText(body?.reason, 2000, "Arsyeja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
