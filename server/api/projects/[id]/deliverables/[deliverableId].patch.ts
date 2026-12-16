import { projectContext } from "../../../../utils/project-access";
import {
  optionalText,
  requiredUuid,
  revisionOf,
  strategyDbError,
} from "../../../../utils/strategy";

/** Director or phase owner; the database enforces which one. */
export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  const id = requiredUuid(getRouterParam(event, "deliverableId"), "Dorëzimi");
  const found = await admin
    .from("project_phase_deliverables")
    .select("id,project_phases!inner(project_id)")
    .eq("id", id)
    .eq("project_phases.project_id", projectId)
    .maybeSingle();
  if (found.error)
    throw createError({ statusCode: 503, message: "Dorëzimi nuk u ngarkua." });
  if (!found.data)
    throw createError({ statusCode: 404, message: "Dorëzimi nuk u gjet." });
  const body = await readBody(event);
  if (typeof body?.done !== "boolean")
    throw createError({ statusCode: 400, message: "Zgjidh gjendjen." });
  const { data, error } = await admin.rpc("lifecycle_set_deliverable", {
    p_actor: actor.id,
    p_id: id,
    p_expected_revision: revisionOf(body.revision),
    p_done: body.done,
    p_note: optionalText(body.note, 2000, "Evidenca") as string,
    p_url: optionalText(body.url, 500, "Lidhja") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
