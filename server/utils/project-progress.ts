import { serverSupabaseUser } from "#supabase/server";
import type { H3Event } from "h3";
import { hrAdmin, validId } from "./hr";

// Use verified session identity; never trust caller-supplied role or actor IDs.
export async function projectProgressContext(event: H3Event) {
  const user = await serverSupabaseUser(event).catch(() => null);
  if (!user?.sub)
    throw createError({ statusCode: 401, message: "Kyçu përsëri." });
  const id = validId(getRouterParam(event, "id"));
  const admin = hrAdmin(event);
  const [profileResult, projectResult, assignmentResult] = await Promise.all([
    admin
      .from("profiles")
      .select("id,role,is_active")
      .eq("id", user.sub)
      .single(),
    admin
      .from("projects")
      .select("id,name,is_active")
      .eq("id", id)
      .maybeSingle(),
    admin
      .from("project_assignments")
      .select("user_id")
      .eq("project_id", id)
      .eq("user_id", user.sub)
      .maybeSingle(),
  ]);
  if (profileResult.error || !profileResult.data?.is_active)
    throw createError({ statusCode: 403, message: "Nuk ke qasje." });
  if (projectResult.error || assignmentResult.error)
    throw createError({
      statusCode: 503,
      message: "Qasja në projekt nuk mund të verifikohet. Provo përsëri.",
    });
  const actor = profileResult.data;
  const project = projectResult.data;
  if (
    !project ||
    (actor.role !== "owner" &&
      (!project.is_active ||
        (actor.role !== "manager" && !assignmentResult.data)))
  )
    throw createError({
      statusCode: 403,
      message: "Nuk ke qasje në këtë projekt.",
    });
  return {
    admin,
    actor,
    project,
    canWrite: actor.role === "manager" && project.is_active,
  };
}

export function projectProgressDbError(error: {
  code?: string;
  message: string;
}) {
  if (["42703", "42883", "PGRST202", "PGRST204"].includes(error.code || ""))
    throw createError({
      statusCode: 503,
      message:
        "Migrimi i progresit mujor nuk është instaluar. Kontakto administratorin.",
    });
  const statusCode =
    error.code === "42501"
      ? 403
      : error.code === "PT409"
        ? 409
        : error.code === "P0002"
          ? 404
          : ["55P03", "57014"].includes(error.code || "")
            ? 503
            : 400;
  throw createError({ statusCode, message: error.message });
}
