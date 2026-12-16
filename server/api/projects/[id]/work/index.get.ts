import { todayInBudapest } from "../../../../../shared/utils/okr";
import {
  namesOf,
  ownerCandidates,
  projectContext,
} from "../../../../utils/project-access";

export default defineEventHandler(async (event) => {
  const { admin, actor, client, projectId } = await projectContext(event);
  const canManage = actor.role === "owner";
  const fail = () =>
    createError({ statusCode: 503, message: "Detyrat nuk u ngarkuan." });

  const [items, workflows, categories, milestones] = await Promise.all([
    client
      .from("work_items")
      .select("*")
      .eq("project_id", projectId)
      .order("number")
      .limit(1000),
    client.from("work_workflows").select("code,statuses"),
    client
      .from("work_categories")
      .select("code,label,workflow_code")
      .order("position"),
    client
      .from("milestones")
      .select("id,title")
      .eq("project_id", projectId)
      .neq("status", "cancelled")
      .order("planned_date"),
  ]);
  if (items.error || workflows.error || categories.error || milestones.error)
    throw fail();

  const ids = items.data.map((i) => i.id);
  const [dependencies, criteria] = ids.length
    ? await Promise.all([
        client
          .from("work_item_dependencies")
          .select("work_item_id,depends_on_id")
          .in("work_item_id", ids),
        client
          .from("work_item_criteria")
          .select("id,work_item_id,title,mandatory,met,met_by")
          .in("work_item_id", ids)
          .order("created_at"),
      ])
    : [
        { data: [], error: null },
        { data: [], error: null },
      ];
  if (dependencies.error || criteria.error) throw fail();

  return {
    canManage,
    canAssign: canManage || actor.role === "manager",
    actorId: actor.id,
    today: todayInBudapest(),
    items: items.data.map((item) => ({
      ...item,
      dependsOn: dependencies
        .data!.filter((d) => d.work_item_id === item.id)
        .map((d) => d.depends_on_id),
      criteria: criteria.data!.filter((c) => c.work_item_id === item.id),
    })),
    categories: categories.data.map((c) => ({
      code: c.code,
      label: c.label,
      workflow:
        workflows.data.find((w) => w.code === c.workflow_code)?.statuses || [],
    })),
    milestones: milestones.data,
    members: await ownerCandidates(admin, projectId),
    people: await namesOf(
      admin,
      items.data.flatMap((i) => [
        i.assignee_id,
        i.reviewer_id,
        i.blocker_owner_id,
      ]),
    ),
  };
});
