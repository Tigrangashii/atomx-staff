import { serverSupabaseClient } from "#supabase/server";
import type { H3Event } from "h3";
import { requiredUuid, strategyContext } from "./strategy";

/**
 * Project visibility is decided by the existing RLS policies: the row is read
 * with the caller's own session and a hidden project looks like a missing one.
 */
export async function projectContext(event: H3Event) {
  const { admin, actor } = await strategyContext(event);
  const projectId = requiredUuid(getRouterParam(event, "id"), "Projekti");
  const client = await serverSupabaseClient(event);
  const { data: project, error } = await client
    .from("projects")
    .select("id,name,project_type,type_confirmed,is_active")
    .eq("id", projectId)
    .maybeSingle();
  if (error)
    throw createError({ statusCode: 503, message: "Projekti nuk u ngarkua." });
  if (!project)
    throw createError({ statusCode: 404, message: "Projekti nuk u gjet." });
  return { admin, actor, client, project, projectId };
}

type Admin = Awaited<ReturnType<typeof projectContext>>["admin"];

/** People who may be made responsible for work inside a project. */
export async function ownerCandidates(admin: Admin, projectId: string) {
  const [staff, assigned] = await Promise.all([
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
  if (staff.error || assigned.error)
    throw createError({ statusCode: 503, message: "Stafi nuk u ngarkua." });
  const members = new Set(assigned.data.map((a) => a.user_id));
  return staff.data
    .filter((s) => s.role !== "user" || members.has(s.id))
    .map((s) => ({ id: s.id, full_name: s.full_name }));
}

/** Display names for ids the caller is already allowed to see. */
export async function namesOf(admin: Admin, ids: (string | null)[]) {
  const unique = [...new Set(ids.filter((id): id is string => Boolean(id)))];
  if (!unique.length) return {} as Record<string, string>;
  const { data, error } = await admin
    .from("profiles")
    .select("id,full_name")
    .in("id", unique);
  if (error)
    throw createError({ statusCode: 503, message: "Emrat nuk u ngarkuan." });
  return Object.fromEntries(
    data.map((p) => [p.id, p.full_name || "Pa emër"]),
  ) as Record<string, string>;
}
