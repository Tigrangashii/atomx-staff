import { todayInBudapest } from "../../../../shared/utils/okr";
import {
  namesOf,
  ownerCandidates,
  projectContext,
} from "../../../utils/project-access";

export default defineEventHandler(async (event) => {
  const { admin, actor, client, projectId } = await projectContext(event);
  const canManage = actor.role === "owner";
  const fail = () =>
    createError({ statusCode: 503, message: "Roadmap-i nuk u ngarkua." });

  const [milestones, baselines, phases, tasks] = await Promise.all([
    client
      .from("milestones")
      .select("*")
      .eq("project_id", projectId)
      .order("planned_date", { nullsFirst: false })
      .order("created_at"),
    client
      .from("roadmap_baselines")
      .select("id,version,snapshot,reason,approved_by_name,approved_at")
      .eq("project_id", projectId)
      .order("version", { ascending: false }),
    client
      .from("project_phases")
      .select("id,name,position")
      .eq("project_id", projectId)
      .order("position"),
    client
      .from("work_items")
      .select("status,completed_at")
      .eq("project_id", projectId)
      .limit(2000),
  ]);
  if (milestones.error || baselines.error || phases.error || tasks.error)
    throw fail();

  const ids = milestones.data.map((m) => m.id);
  const dependencies = ids.length
    ? await client
        .from("milestone_dependencies")
        .select("milestone_id,depends_on_id")
        .in("milestone_id", ids)
    : { data: [], error: null };
  if (dependencies.error) throw fail();

  return {
    canManage,
    actorId: actor.id,
    today: todayInBudapest(),
    milestones: milestones.data.map((m) => ({
      ...m,
      dependsOn: dependencies
        .data!.filter((d) => d.milestone_id === m.id)
        .map((d) => d.depends_on_id),
    })),
    baselines: baselines.data,
    phases: phases.data,
    tasks: tasks.data,
    owners: canManage ? await ownerCandidates(admin, projectId) : [],
    people: await namesOf(
      admin,
      milestones.data.map((m) => m.owner_id),
    ),
  };
});
