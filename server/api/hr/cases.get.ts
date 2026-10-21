import { hrActor, hrDbError, validId } from "../../utils/hr";
export default defineEventHandler(async (event) => {
  const { admin, actor } = await hrActor(event);
  const params = getQuery(event);
  if (
    !["report", "leave", "equipment", "disciplinary"].includes(
      String(params.kind),
    )
  )
    throw createError({ statusCode: 400, message: "Lloj i pavlefshëm." });
  let query = admin
    .from("hr_cases")
    .select("*,employee:profiles!hr_cases_employee_id_fkey(avatar_url)")
    .eq("kind", params.kind)
    .order("created_at", { ascending: false })
    .order("id");
  if (actor.role === "user" || params.mine === "true")
    query = query.eq("employee_id", actor.id);
  if (params.sourceId) query = query.eq("source_id", validId(params.sourceId));
  // Pagination avoids silently truncating larger teams/history.
  const offset = Math.max(0, Number(params.offset) || 0);
  const limit = Math.min(
    500,
    Math.max(1, Math.floor(Number(params.limit) || 500)),
  );
  const { data, error } = await query.range(offset, offset + limit - 1);
  if (error) hrDbError(error);
  return data || [];
});
