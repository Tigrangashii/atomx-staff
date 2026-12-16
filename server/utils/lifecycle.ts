import type { H3Event } from "h3";
import { projectContext } from "./project-access";
import { requiredUuid } from "./strategy";

/** The phase in the URL must belong to the project in the URL. */
export async function phaseContext(event: H3Event) {
  const context = await projectContext(event);
  const phaseId = requiredUuid(getRouterParam(event, "phaseId"), "Faza");
  const { data, error } = await context.admin
    .from("project_phases")
    .select("id")
    .eq("id", phaseId)
    .eq("project_id", context.projectId)
    .maybeSingle();
  if (error)
    throw createError({ statusCode: 503, message: "Faza nuk u ngarkua." });
  if (!data)
    throw createError({ statusCode: 404, message: "Faza nuk u gjet." });
  return { ...context, phaseId };
}
