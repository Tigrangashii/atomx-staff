import { readStaffPhoto, staffPhotoContext } from "../../../utils/staff-photo";
import {
  isStaffPhotoPath,
  staffPhotoMime,
} from "../../../../shared/utils/staff-photo";

export default defineEventHandler(async (event) => {
  const { actor, target, admin, id } = await staffPhotoContext(event);
  // Employees may never change their own photo, including by calling this API directly.
  if (actor.role !== "owner" && actor.role !== "manager")
    throw createError({
      statusCode: 403,
      message: "Fotografinë e menaxhon HR ose Drejtori.",
    });
  const bytes = await readStaffPhoto(event);
  const mime = staffPhotoMime(bytes);
  if (!mime)
    throw createError({
      statusCode: 400,
      message: "Lejohen vetëm fotografi JPG, PNG dhe WebP.",
    });
  const extension =
    mime === "image/jpeg" ? "jpg" : mime === "image/png" ? "png" : "webp";
  const path = `${id}/${crypto.randomUUID()}.${extension}`;
  const { error: uploadError } = await admin.storage
    .from("staff-photos")
    .upload(path, bytes, { contentType: mime, upsert: false });
  if (uploadError)
    throw createError({
      statusCode: 503,
      message: "Fotografia nuk u ngarkua. Kontrollo migrimin e fotografive.",
    });
  // Role checks and compare-and-set are repeated under database locks.
  const { data, error } = await admin.rpc("hr_set_staff_photo", {
    p_actor: actor.id,
    p_employee: id,
    p_path: path,
    p_previous: target.avatar_url,
  });
  if (error || !data) {
    await admin.storage.from("staff-photos").remove([path]);
    throw createError({
      statusCode:
        error?.code === "42501"
          ? 403
          : ["PGRST202", "42883"].includes(error?.code || "")
            ? 503
            : 409,
      message:
        "Profili ndryshoi ose fotografia nuk u ruajt. Kontrollo migrimin dhe rifresko para se të provosh përsëri.",
    });
  }
  if (isStaffPhotoPath(target.avatar_url, id))
    await admin.storage.from("staff-photos").remove([target.avatar_url]);
  return { avatar_url: path };
});
