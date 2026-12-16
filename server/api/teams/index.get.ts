import { strategyContext } from "../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const canManage = ["owner", "manager"].includes(actor.role);
  const [teams, people] = await Promise.all([
    admin
      .from("teams")
      .select("id,name,lead_id, members:team_members(profile_id)")
      .eq("is_active", true)
      .order("name"),
    admin
      .from("profiles")
      .select("id,full_name")
      .eq("is_active", true)
      .order("full_name"),
  ]);
  if (teams.error || people.error)
    throw createError({ statusCode: 503, message: "Ekipet nuk u ngarkuan." });
  const name = new Map(people.data.map((p) => [p.id, p.full_name || "—"]));
  return {
    canManage,
    people: canManage
      ? people.data.map((p) => ({ id: p.id, name: p.full_name || "—" }))
      : [],
    teams: (teams.data as any[]).map((t) => ({
      id: t.id as string,
      name: t.name as string,
      leadId: t.lead_id as string | null,
      leadName: t.lead_id ? name.get(t.lead_id) || null : null,
      // People who left the company are no longer listed.
      members: (t.members as { profile_id: string }[])
        .filter((m) => name.has(m.profile_id))
        .map((m) => ({ id: m.profile_id, name: name.get(m.profile_id)! })),
    })),
  };
});
