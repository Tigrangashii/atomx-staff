import {
  attachmentType,
  cleanFileName,
  MAX_ATTACHMENT_BYTES,
} from "../../../../../../../shared/utils/attachments";
import { strategyDbError } from "../../../../../../utils/strategy";
import { workContext } from "../../../../../../utils/work";

/** Anyone on the project may attach a file to a task. */
export default defineEventHandler(async (event) => {
  const { admin, actor, itemId } = await workContext(event);
  const tooBig = () =>
    createError({
      statusCode: 400,
      message: "Skedari duhet të jetë deri në 4 MB.",
    });
  // Refuse before reading an oversized body into memory.
  if (
    Number(getHeader(event, "content-length") || 0) >
    MAX_ATTACHMENT_BYTES + 100_000
  )
    throw tooBig();
  const parts = await readMultipartFormData(event);
  const file = parts?.find((p) => p.name === "file" && p.filename);
  if (!file?.data.length || file.data.length > MAX_ATTACHMENT_BYTES)
    throw tooBig();
  const name = cleanFileName(file.filename!);
  const mime = attachmentType(name);
  if (!mime)
    throw createError({
      statusCode: 400,
      message: "Lejohen: PDF, foto, Word, Excel, PowerPoint, TXT, CSV dhe ZIP.",
    });

  const id = crypto.randomUUID();
  const path = `${itemId}/${id}`;
  const bucket = admin.storage.from("work-attachments");
  const upload = await bucket.upload(path, file.data, {
    contentType: mime,
    upsert: false,
  });
  if (upload.error)
    throw createError({ statusCode: 503, message: "Skedari nuk u ngarkua." });
  const { error } = await admin.rpc("work_add_attachment", {
    p_actor: actor.id,
    p_item: itemId,
    p_id: id,
    p_name: name,
    p_path: path,
    p_mime: mime,
    p_size: file.data.length,
  });
  if (error) {
    await bucket.remove([path]);
    strategyDbError(error);
  }
  return { id };
});
