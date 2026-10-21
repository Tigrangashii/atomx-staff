import { hrActor, validId, hrDbError } from "../../../utils/hr";
export default defineEventHandler(async (event) => {
  const { admin, actor } = await hrActor(event);
  const { data: file, error } = await admin
    .from("disciplinary_documents")
    .select("storage_path,case_id")
    .eq("id", validId(getRouterParam(event, "id")))
    .single();
  if (error || !file)
    throw createError({ statusCode: 404, message: "Dokumenti nuk u gjet." });
  const { data: item } = await admin
    .from("hr_cases")
    .select("employee_id")
    .eq("id", file.case_id)
    .single();
  if (!item || (actor.role === "user" && item.employee_id !== actor.id))
    throw createError({ statusCode: 404, message: "Dokumenti nuk u gjet." });
  const { data, error: signedError } = await admin.storage
    .from("hr-documents")
    .createSignedUrl(file.storage_path, 60);
  if (signedError) hrDbError(signedError);
  return { url: data!.signedUrl };
});
