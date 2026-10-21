import { hrActor, hrDbError, validId } from "../../../utils/hr";
export default defineEventHandler(async (event) => {
  const { admin, actor } = await hrActor(event);
  const { data: item, error } = await admin
    .from("hr_cases")
    .select("*,employee:profiles!hr_cases_employee_id_fkey(avatar_url)")
    .eq("id", validId(getRouterParam(event, "id")))
    .maybeSingle();
  if (error) hrDbError(error);
  if (!item || (actor.role === "user" && item.employee_id !== actor.id))
    throw createError({ statusCode: 404, message: "Kërkesa nuk u gjet." });
  const { data: history, error: historyError } = await admin
    .from("hr_case_events")
    .select("*")
    .eq("case_id", item.id)
    .order("created_at");
  if (historyError) hrDbError(historyError);
  const { data: files, error: fileError } = await admin
    .from("disciplinary_documents")
    .select("id,file_name,mime_type,file_size,created_at")
    .eq("case_id", item.id)
    .order("created_at");
  if (fileError) hrDbError(fileError);
  return { item, history: history || [], files: files || [] };
});
