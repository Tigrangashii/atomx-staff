import { projectContext } from "../../../../utils/project-access";
import { strategyDbError } from "../../../../utils/strategy";
import { requireTaskManager, workPayload } from "../../../../utils/work";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireTaskManager(actor);
  const { data, error } = await admin.rpc("work_save_item", {
    p_actor: actor.id,
    p_project: projectId,
    p_id: null as unknown as string,
    p_expected_revision: 0,
    p_data: workPayload(await readBody(event)),
  });
  if (error) strategyDbError(error);
  return data;
});
