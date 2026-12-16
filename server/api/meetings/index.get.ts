import { strategyContext } from "../../utils/strategy";

/** The person's own upcoming meetings: invited to, or created by them. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  // Everyone may create; only the creator or the Director changes a meeting.
  const canCreate = true;
  const fail = () =>
    createError({ statusCode: 503, message: "Takimet nuk u ngarkuan." });

  const mine = await admin
    .from("meeting_participants")
    .select("meeting_id")
    .eq("profile_id", actor.id)
    .limit(1000);
  if (mine.error) throw fail();
  const ids = mine.data.map((m) => m.meeting_id);
  const visible = [`created_by.eq.${actor.id}`];
  if (ids.length) visible.push(`id.in.(${ids.join(",")})`);

  // A meeting stays listed for a few hours after it starts.
  const since = new Date(Date.now() - 8 * 3600_000).toISOString();
  const [meetings, people] = await Promise.all([
    admin
      .from("meetings")
      .select("*, participants:meeting_participants(profile_id)")
      .or(visible.join(","))
      .is("cancelled_at", null)
      .gte("starts_at", since)
      .order("starts_at")
      .limit(50),
    admin
      .from("profiles")
      .select("id,full_name")
      .eq("is_active", true)
      .order("full_name"),
  ]);
  if (meetings.error || people.error) throw fail();
  const name = new Map(people.data.map((p) => [p.id, p.full_name || "—"]));

  return {
    canCreate,
    people: canCreate
      ? people.data.map((p) => ({ id: p.id, name: p.full_name || "—" }))
      : [],
    meetings: (meetings.data as any[]).map((m) => ({
      id: m.id as string,
      title: m.title as string,
      startsAt: m.starts_at as string,
      duration: m.duration_minutes as number,
      place: m.place as string | null,
      notes: m.notes as string | null,
      revision: m.revision as number,
      participants: (m.participants as { profile_id: string }[]).map((p) => ({
        id: p.profile_id,
        name: name.get(p.profile_id) || "—",
      })),
      canEdit:
        canCreate && (m.created_by === actor.id || actor.role === "owner"),
    })),
  };
});
