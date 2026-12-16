import type { H3Event } from "h3";
import { projectContext } from "./project-access";
import {
  optionalDate,
  optionalText,
  optionalUuid,
  requiredUuid,
} from "./strategy";

/** The milestone in the URL must belong to the project in the URL. */
export async function milestoneContext(event: H3Event) {
  const context = await projectContext(event);
  const milestoneId = requiredUuid(
    getRouterParam(event, "milestoneId"),
    "Milestone",
  );
  const { data, error } = await context.admin
    .from("milestones")
    .select("id")
    .eq("id", milestoneId)
    .eq("project_id", context.projectId)
    .maybeSingle();
  if (error)
    throw createError({ statusCode: 503, message: "Milestone nuk u ngarkua." });
  if (!data)
    throw createError({ statusCode: 404, message: "Milestone nuk u gjet." });
  return { ...context, milestoneId };
}

export function milestonePayload(body: Record<string, unknown> | undefined) {
  const deps = body?.dependsOn ?? [];
  if (!Array.isArray(deps) || deps.length > 50)
    throw createError({ statusCode: 400, message: "Varësi të pavlefshme." });
  return {
    title: optionalText(body?.title, 200, "Titulli"),
    description: optionalText(body?.description, 2000, "Përshkrimi"),
    owner_id: optionalUuid(body?.ownerId, "Përgjegjësi"),
    phase_id: optionalUuid(body?.phaseId, "Faza"),
    planned_date: optionalDate(body?.plannedDate, "Data"),
    depends_on: deps.map((id) => requiredUuid(id, "Varësia")),
  };
}
