import { hrActor, validId, hrDbError } from "../../../../utils/hr";
export default defineEventHandler(async (event) => {
  const { admin, actor } = await hrActor(event);
  const id = validId(getRouterParam(event, "id"));
  const { data: item, error } = await admin
    .from("hr_cases")
    .select("kind,state,revision")
    .eq("id", id)
    .single();
  if (error || !item)
    throw createError({ statusCode: 404, message: "Kërkesa nuk u gjet." });
  if (
    actor.role !== "manager" ||
    item.kind !== "disciplinary" ||
    !["submitted", "returned", "approved"].includes(item.state)
  )
    throw createError({
      statusCode: 403,
      message: "Ngarkimi nuk lejohet në këtë hap.",
    });
  const parts = await readMultipartFormData(event);
  const file = parts?.find((p) => p.name === "file" && p.filename);
  if (!file?.data.length || file.data.length > 10 * 1024 * 1024)
    throw createError({
      statusCode: 400,
      message: "Dokumenti duhet të jetë deri në 10MB.",
    });
  const b = file.data;
  const mime =
    b.subarray(0, 5).toString() === "%PDF-"
      ? "application/pdf"
      : b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff
        ? "image/jpeg"
        : b
              .subarray(0, 8)
              .equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))
          ? "image/png"
          : null;
  if (!mime)
    throw createError({
      statusCode: 400,
      message: "Lejohen vetëm PDF, JPG dhe PNG të vlefshme.",
    });
  const fileId = crypto.randomUUID();
  const path = `${id}/${fileId}`;
  const { error: uploadError } = await admin.storage
    .from("hr-documents")
    .upload(path, b, { contentType: mime, upsert: false });
  if (uploadError) hrDbError(uploadError);
  const { error: insertError } = await admin.rpc("hr_register_file", {
    p_actor: actor.id,
    p_id: id,
    p_revision: item.revision,
    p_file: fileId,
    p_name: file.filename!.slice(0, 200),
    p_path: path,
    p_mime: mime,
    p_size: b.length,
  });
  if (insertError) {
    await admin.storage.from("hr-documents").remove([path]);
    hrDbError(insertError);
  }
  return { success: true };
});
