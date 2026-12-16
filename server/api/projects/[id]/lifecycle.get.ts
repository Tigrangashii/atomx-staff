import { todayInBudapest } from "../../../../shared/utils/okr";
import { projectContext } from "../../../utils/project-access";

/** Rows are read with the caller's session; RLS hides money from non-Directors. */
export default defineEventHandler(async (event) => {
  const { admin, actor, client, project, projectId } =
    await projectContext(event);
  const canManage = actor.role === "owner";
  const fail = () =>
    createError({ statusCode: 503, message: "Fazat nuk u ngarkuan." });

  const [phases, decisions] = await Promise.all([
    client
      .from("project_phases")
      .select("*")
      .eq("project_id", projectId)
      .order("position"),
    client
      .from("project_decisions")
      .select("id,decision,reason,decided_by_name,decided_at")
      .eq("project_id", projectId)
      .order("decided_at", { ascending: false })
      .limit(20),
  ]);
  if (phases.error || decisions.error) throw fail();
  const ids = phases.data.map((p) => p.id);

  const [deliverables, finance] = await Promise.all([
    ids.length
      ? client
          .from("project_phase_deliverables")
          .select("*")
          .in("phase_id", ids)
          .order("position")
      : Promise.resolve({ data: [], error: null }),
    ids.length && canManage
      ? client.from("project_phase_finance").select("*").in("phase_id", ids)
      : Promise.resolve({ data: [], error: null }),
  ]);
  if (deliverables.error || finance.error) throw fail();

  let templates: { id: string; name: string }[] = [];
  let owners: { id: string; full_name: string | null }[] = [];
  if (canManage) {
    const [t, staff, assigned] = await Promise.all([
      client
        .from("lifecycle_templates")
        .select("id,name")
        .eq("project_type", project.project_type),
      admin
        .from("profiles")
        .select("id,full_name,role")
        .eq("is_active", true)
        .order("full_name"),
      admin
        .from("project_assignments")
        .select("user_id")
        .eq("project_id", projectId),
    ]);
    if (t.error || staff.error || assigned.error) throw fail();
    templates = t.data;
    const members = new Set(assigned.data.map((a) => a.user_id));
    owners = staff.data
      .filter((s) => s.role !== "user" || members.has(s.id))
      .map((s) => ({ id: s.id, full_name: s.full_name }));
  }

  const peopleIds = new Set<string>();
  for (const p of phases.data) if (p.owner_id) peopleIds.add(p.owner_id);
  for (const d of deliverables.data!) if (d.done_by) peopleIds.add(d.done_by);
  const people = peopleIds.size
    ? await admin
        .from("profiles")
        .select("id,full_name")
        .in("id", [...peopleIds])
    : { data: [], error: null };
  if (people.error) throw fail();

  return {
    canManage,
    actorId: actor.id,
    today: todayInBudapest(),
    phases: phases.data.map((p) => {
      const money = finance.data!.find((f) => f.phase_id === p.id);
      return {
        ...p,
        deliverables: deliverables.data!.filter((d) => d.phase_id === p.id),
        finance: money
          ? {
              currency: money.currency,
              approved_budget:
                money.approved_budget === null
                  ? null
                  : Number(money.approved_budget),
              actual_cost:
                money.actual_cost === null ? null : Number(money.actual_cost),
            }
          : null,
      };
    }),
    templates,
    decisions: decisions.data,
    people: Object.fromEntries(
      people.data!.map((p) => [p.id, p.full_name || "Pa emër"]),
    ),
    owners,
  };
});
