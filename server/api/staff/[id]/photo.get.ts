import { staffPhotoContext } from "../../../utils/staff-photo";
import {
  isStaffPhotoPath,
  staffPhotoMime,
} from "../../../../shared/utils/staff-photo";

export default defineEventHandler(async (event) => {
  const { target, admin, id } = await staffPhotoContext(event);
  if (!isStaffPhotoPath(target.avatar_url, id)) return sendNoContent(event);
  const { data, error } = await admin.storage
    .from("staff-photos")
    .download(target.avatar_url);
  if (error || !data)
    throw createError({ statusCode: 404, message: "Fotografia nuk u gjet." });
  const buffer = Buffer.from(await data.arrayBuffer());
  const mime = staffPhotoMime(buffer);
  if (!mime) return sendNoContent(event);
  setHeaders(event, {
    "content-type": mime,
    "cache-control": "private, max-age=300",
    "x-content-type-options": "nosniff",
  });
  return buffer;
});
