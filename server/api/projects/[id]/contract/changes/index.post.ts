import { projectContext } from "../../../../../utils/project-access";
import {
  optionalNumber,
  optionalText,
  requireDirector,
  strategyDbError,
} from "../../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("contract_add_change", {
    p_actor: actor.id,
    p_project: projectId,
    p_data: {
      title: optionalText(body?.title, 200, "Titulli"),
      description: optionalText(body?.description, 4000, "Përshkrimi"),
      amount: optionalNumber(body?.amount, "Shuma"),
      extra_hours: optionalNumber(body?.extraHours, "Orët shtesë"),
    },
  });
  if (error) strategyDbError(error);
  return data;
});
