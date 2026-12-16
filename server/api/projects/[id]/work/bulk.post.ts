import { projectContext } from "../../../../utils/project-access";
import {
  optionalUuid,
  requiredUuid,
  strategyDbError,
} from "../../../../utils/strategy";
import { requireTaskManager } from "../../../../utils/work";

/** Give several open tasks of one project to one person (or to nobody). */
export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireTaskManager(actor);
  const body = await readBody(event);
  const ids = body?.itemIds;
  if (!Array.isArray(ids) || !ids.length || ids.length > 100)
    throw createError({
      statusCode: 400,
      message: "Zgjidh nga 1 deri në 100 detyra.",
    });
  const { data, error } = await admin.rpc("work_bulk_assign", {
    p_actor: actor.id,
    p_project: projectId,
    p_items: ids.map((id) => requiredUuid(id, "Detyra")),
    p_assignee: optionalUuid(body?.assigneeId, "Përgjegjësi") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
