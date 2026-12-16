import { serverSupabaseClient } from "#supabase/server";
import { likePattern, taskNumber } from "../../../shared/utils/search";
import { strategyContext } from "../../utils/strategy";

const PER_KIND = 6;

/**
 * Search across modules with the caller's own session, so RLS decides what can
 * be found: a person only sees results they could open anyway.
 */
export default defineEventHandler(async (event) => {
  await strategyContext(event);
  const q = String(getQuery(event).q || "")
    .trim()
    .slice(0, 80);
  const number = taskNumber(q);
  if (q.length < 2 && number === null) return { results: [] };
  const client = await serverSupabaseClient(event);
  const like = likePattern(q);

  const tasks = client
    .from("work_items")
    .select("id,number,title,project_id")
    .neq("status", "cancelled")
    .limit(PER_KIND);
  const [projects, items, milestones, objectives, risks, leads] =
    await Promise.all([
      client
        .from("projects")
        .select("id,name")
        .ilike("name", like)
        .limit(PER_KIND),
      number === null ? tasks.ilike("title", like) : tasks.eq("number", number),
      client
        .from("milestones")
        .select("id,title,project_id")
        .ilike("title", like)
        .limit(PER_KIND),
      client
        .from("objectives")
        .select("id,title")
        .ilike("title", like)
        .limit(PER_KIND),
      client
        .from("risks")
        .select("id,title")
        .ilike("title", like)
        .limit(PER_KIND),
      client
        .from("crm_leads")
        .select("id,name")
        .ilike("name", like)
        .limit(PER_KIND),
    ]);
  const all = [projects, items, milestones, objectives, risks, leads];
  if (all.some((r) => r.error))
    throw createError({ statusCode: 503, message: "Kërkimi dështoi." });

  const result = (kind: string, id: string, label: string, to: string) => ({
    kind,
    id,
    label,
    to,
  });
  return {
    results: [
      ...(projects.data as any[]).map((p) =>
        result("Projekti", p.id, p.name, `/projects/${p.id}`),
      ),
      ...(items.data as any[]).map((t) =>
        result(
          "Detyra",
          t.id,
          `#${t.number} ${t.title}`,
          `/projects/${t.project_id}?task=${t.id}`,
        ),
      ),
      ...(milestones.data as any[]).map((m) =>
        result("Milestone", m.id, m.title, `/projects/${m.project_id}`),
      ),
      ...(objectives.data as any[]).map((o) =>
        result("Objektivi", o.id, o.title, "/strategy"),
      ),
      ...(risks.data as any[]).map((r) =>
        result("Rreziku", r.id, r.title, "/risks"),
      ),
      ...(leads.data as any[]).map((l) =>
        result("Kontakti", l.id, l.name, "/commercial"),
      ),
    ],
  };
});
