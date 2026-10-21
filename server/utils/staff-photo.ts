import { serverSupabaseClient, serverSupabaseUser } from "#supabase/server";
import type { H3Event } from "h3";
import { hrAdmin, validId } from "./hr";
import { staffPhotoMaxBytes } from "../../shared/utils/staff-photo";

export async function readStaffPhoto(event: H3Event) {
  const type = getHeader(event, "content-type") || "";
  if (!type.startsWith("multipart/form-data"))
    throw createError({ statusCode: 400, message: "Zgjidh një fotografi." });
  const limit = staffPhotoMaxBytes + 65536;
  if (Number(getHeader(event, "content-length")) > limit)
    throw createError({
      statusCode: 413,
      message: "Fotografia duhet të jetë deri në 2MB.",
    });
  const stream = getRequestWebStream(event);
  if (!stream)
    throw createError({ statusCode: 400, message: "Zgjidh një fotografi." });
  const reader = stream.getReader();
  const chunks: Buffer[] = [];
  let size = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > limit) {
        await reader.cancel();
        throw createError({
          statusCode: 413,
          message: "Fotografia duhet të jetë deri në 2MB.",
        });
      }
      chunks.push(Buffer.from(value));
    }
  } finally {
    reader.releaseLock();
  }
  const form = await new Response(Buffer.concat(chunks), {
    headers: { "content-type": type },
  })
    .formData()
    .catch(() => {
      throw createError({
        statusCode: 400,
        message: "Fotografi e pavlefshme.",
      });
    });
  const photo = form.get("photo");
  if (
    !photo ||
    typeof photo === "string" ||
    photo.size === 0 ||
    photo.size > staffPhotoMaxBytes
  )
    throw createError({
      statusCode: 400,
      message: "Zgjidh një fotografi deri në 2MB.",
    });
  return Buffer.from(await photo.arrayBuffer());
}

export async function staffPhotoContext(event: H3Event) {
  const user = await serverSupabaseUser(event).catch(() => null);
  if (!user?.sub)
    throw createError({ statusCode: 401, message: "Kyçu përsëri." });
  const id = validId(getRouterParam(event, "id"));
  const client = await serverSupabaseClient(event);
  const [actorResult, targetResult] = await Promise.all([
    client
      .from("profiles")
      .select("id,role,is_active")
      .eq("id", user.sub)
      .single(),
    client
      .from("profiles")
      .select("id,role,is_active,avatar_url")
      .eq("id", id)
      .maybeSingle(),
  ]);
  if (actorResult.error || !actorResult.data?.is_active)
    throw createError({ statusCode: 403, message: "Nuk ke qasje." });
  if (targetResult.error || !targetResult.data)
    throw createError({ statusCode: 404, message: "Profili nuk u gjet." });
  return {
    actor: actorResult.data,
    target: targetResult.data,
    admin: hrAdmin(event),
    id,
  };
}
