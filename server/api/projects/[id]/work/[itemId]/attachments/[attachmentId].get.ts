import { requiredUuid } from "../../../../../../utils/strategy";
import { workContext } from "../../../../../../utils/work";

/** A one-minute link, always as a download. workContext checked visibility. */
export default defineEventHandler(async (event) => {
  const { admin, itemId } = await workContext(event);
  const id = requiredUuid(getRouterParam(event, "attachmentId"), "Skedari");
  const { data, error } = await admin
    .from("work_item_attachments")
    .select("file_name,storage_path")
    .eq("id", id)
    .eq("work_item_id", itemId)
    .maybeSingle();
  if (error || !data)
    throw createError({ statusCode: 404, message: "Skedari nuk u gjet." });
  const signed = await admin.storage
    .from("work-attachments")
    .createSignedUrl(data.storage_path, 60, { download: data.file_name });
  if (signed.error)
    throw createError({ statusCode: 503, message: "Skedari nuk u hap." });
  return { url: signed.data.signedUrl };
});
