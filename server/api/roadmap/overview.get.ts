import { serverSupabaseClient } from "#supabase/server";
import { todayInBudapest } from "../../../shared/utils/okr";
import { strategyContext } from "../../utils/strategy";

/** Portfolio roadmap: only projects and milestones the caller may read. */
export default defineEventHandler(async (event) => {
  await strategyContext(event);
  const client = await serverSupabaseClient(event);
  const fail = () =>
    createError({ statusCode: 503, message: "Roadmap-i nuk u ngarkua." });
  const [projects, milestones, dependencies] = await Promise.all([
    client
      .from("projects")
      .select("id,name,project_type")
      .eq("is_active", true)
      .order("name"),
    client
      .from("milestones")
      .select("id,project_id,title,status,planned_date,actual_date")
      .order("planned_date", { nullsFirst: false })
      .limit(1000),
    client
      .from("milestone_dependencies")
      .select("milestone_id,depends_on_id")
      .limit(2000),
  ]);
  if (projects.error || milestones.error || dependencies.error) throw fail();
  const visible = new Set(projects.data.map((p) => p.id));
  return {
    today: todayInBudapest(),
    projects: projects.data,
    milestones: milestones.data
      .filter((m) => visible.has(m.project_id))
      .map((m) => ({
        ...m,
        dependsOn: dependencies.data
          .filter((d) => d.milestone_id === m.id)
          .map((d) => d.depends_on_id),
      })),
  };
});
