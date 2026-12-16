import { serverSupabaseClient } from "#supabase/server";
import { todayInBudapest } from "../../../shared/utils/okr";
import { namesOf } from "../../utils/project-access";
import { strategyContext } from "../../utils/strategy";

/** Risks and decisions the caller may read (RLS). */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const client = await serverSupabaseClient(event);
  const canPropose = ["owner", "manager"].includes(actor.role);
  const [risks, decisions, projects, staff] = await Promise.all([
    client.from("risks").select("*").order("updated_at", { ascending: false }),
    client
      .from("management_decisions")
      .select("*")
      .order("created_at", { ascending: false }),
    client
      .from("projects")
      .select("id,name")
      .eq("is_active", true)
      .order("name"),
    admin
      .from("profiles")
      .select("id,full_name")
      .eq("is_active", true)
      .order("full_name"),
  ]);
  if (risks.error || decisions.error || projects.error || staff.error)
    throw createError({ statusCode: 503, message: "Regjistri nuk u ngarkua." });
  // Someone responsible for a risk or decision still gets that project's name,
  // even when the project itself is not assigned to them.
  const listed = new Set(projects.data.map((p) => p.id));
  const missing = [
    ...new Set(
      [...risks.data, ...decisions.data]
        .map((r) => r.project_id)
        .filter((id): id is string => Boolean(id) && !listed.has(id!)),
    ),
  ];
  const referenced = missing.length
    ? await admin
        .from("projects")
        .select("id,name")
        .eq("is_active", true)
        .in("id", missing)
    : { data: [], error: null };
  if (referenced.error)
    throw createError({ statusCode: 503, message: "Regjistri nuk u ngarkua." });
  return {
    actorId: actor.id,
    isDirector: actor.role === "owner",
    canPropose,
    today: todayInBudapest(),
    risks: risks.data,
    decisions: decisions.data.map((d) => ({
      ...d,
      financial_impact:
        d.financial_impact === null ? null : Number(d.financial_impact),
    })),
    projects: [...projects.data, ...referenced.data!],
    staff: canPropose ? staff.data : [],
    people: await namesOf(admin, [
      ...risks.data.map((r) => r.owner_id),
      ...decisions.data.flatMap((d) => [d.owner_id, d.created_by]),
    ]),
  };
});
