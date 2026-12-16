import { projectContext } from "../../../utils/project-access";

export default defineEventHandler(async (event) => {
  const { actor, client, project, projectId } = await projectContext(event);
  // RLS limits both queries to objectives the caller may read.
  const links = await client
    .from("objective_project_links")
    .select("objective_id,contribution_note,objectives(title,status,period_id)")
    .eq("project_id", projectId)
    .order("created_at");
  if (links.error)
    throw createError({ statusCode: 503, message: "Lidhjet nuk u ngarkuan." });
  const canManage = actor.role === "owner";
  let available: { id: string; title: string; status: string }[] = [];
  if (canManage) {
    const result = await client
      .from("objectives")
      .select("id,title,status")
      .in("status", ["draft", "active"])
      .order("created_at", { ascending: false });
    if (result.error)
      throw createError({
        statusCode: 503,
        message: "Objektivat nuk u ngarkuan.",
      });
    const linked = new Set(links.data.map((l) => l.objective_id));
    available = result.data.filter((o) => !linked.has(o.id));
  }
  return {
    canManage,
    projectType: project.project_type,
    typeConfirmed: project.type_confirmed,
    objectives: links.data.map((l) => {
      const o = l.objectives as unknown as { title: string; status: string };
      return {
        id: l.objective_id,
        title: o?.title ?? "—",
        status: o?.status ?? "draft",
        note: l.contribution_note,
      };
    }),
    available,
  };
});
