import { projectContext } from "../../../../utils/project-access";
import {
  optionalNumber,
  optionalText,
  requireDirector,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  // The position to insert after: 0 = first, empty = at the end.
  const after = optionalNumber(body?.after, "Vendi");
  if (after !== null && (!Number.isInteger(after) || after < 0))
    throw createError({
      statusCode: 400,
      message: "Vendi i fazës nuk është i vlefshëm.",
    });
  const { data, error } = await admin.rpc("lifecycle_insert_phase", {
    p_actor: actor.id,
    p_project: projectId,
    p_name: optionalText(body?.name, 160, "Emri i fazës") as string,
    p_after: after as number,
  });
  if (error) strategyDbError(error);
  return data;
});
