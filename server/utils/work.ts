import type { H3Event } from "h3";
import { PRIORITIES, WORK_TYPES } from "../../shared/utils/work";
import type { Priority, WorkType } from "../../shared/utils/work";
import { projectContext } from "./project-access";
import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalText,
  optionalUuid,
  requiredUuid,
} from "./strategy";

/** Creating, editing and assigning tasks: the Director and HR. */
export function requireTaskManager(actor: { role: string }) {
  if (!["owner", "manager"].includes(actor.role))
    throw createError({
      statusCode: 403,
      message: "Detyrat i cakton Drejtori ose HR.",
    });
}

/** The work item in the URL must belong to the project in the URL. */
export async function workContext(event: H3Event) {
  const context = await projectContext(event);
  const itemId = requiredUuid(getRouterParam(event, "itemId"), "Detyra");
  const { data, error } = await context.admin
    .from("work_items")
    .select("id")
    .eq("id", itemId)
    .eq("project_id", context.projectId)
    .maybeSingle();
  if (error)
    throw createError({ statusCode: 503, message: "Detyra nuk u ngarkua." });
  if (!data)
    throw createError({ statusCode: 404, message: "Detyra nuk u gjet." });
  return { ...context, itemId };
}

export function workPayload(body: Record<string, unknown> | undefined) {
  const deps = body?.dependsOn ?? [];
  if (!Array.isArray(deps) || deps.length > 50)
    throw createError({ statusCode: 400, message: "Varësi të pavlefshme." });
  return {
    item_type: oneOf(
      body?.itemType,
      Object.keys(WORK_TYPES) as WorkType[],
      "llojin e punës",
    ),
    category: optionalText(body?.category, 50, "Kategoria"),
    priority: oneOf(
      body?.priority,
      Object.keys(PRIORITIES) as Priority[],
      "prioritetin",
    ),
    title: optionalText(body?.title, 200, "Titulli"),
    description: optionalText(body?.description, 4000, "Përshkrimi"),
    parent_id: optionalUuid(body?.parentId, "Prindi"),
    milestone_id: optionalUuid(body?.milestoneId, "Milestone"),
    assignee_id: optionalUuid(body?.assigneeId, "Përgjegjësi"),
    reviewer_id: optionalUuid(body?.reviewerId, "Shqyrtuesi"),
    estimated_hours: optionalNumber(body?.estimatedHours, "Orët e vlerësuara"),
    planned_start: optionalDate(body?.plannedStart, "Fillimi"),
    due_date: optionalDate(body?.dueDate, "Afati"),
    depends_on: deps.map((id) => requiredUuid(id, "Varësia")),
  };
}
