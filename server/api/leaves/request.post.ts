import { serverSupabaseClient, serverSupabaseUser } from "#supabase/server";
import { hrActor, scheduleHrEmails } from "../../utils/hr";

export default defineEventHandler(async (event) => {
  const authUser = await serverSupabaseUser(event);
  if (!authUser?.sub)
    throw createError({
      statusCode: 401,
      statusMessage: "Sesioni ka skaduar.",
    });

  const parts = await readMultipartFormData(event);
  const fields = Object.fromEntries(
    (parts || [])
      .filter((part) => !part.filename)
      .map((part) => [part.name, part.data?.toString() || ""]),
  ) as Record<string, string>;
  const certificate = (parts || []).find(
    (part) => part.name === "medicalCertificate" && part.filename,
  );
  const body = fields as {
    leaveType: "annual" | "sick" | "unpaid" | "other";
    startDate: string;
    endDate: string;
    email?: string;
    phone?: string;
    reason?: string;
  };
  if (!body.startDate || !body.endDate || body.endDate < body.startDate) {
    throw createError({
      statusCode: 400,
      statusMessage: "Periudha e pushimit nuk është valide.",
    });
  }
  if (body.leaveType === "sick" && !certificate?.data?.length) {
    throw createError({
      statusCode: 400,
      statusMessage: "Vërtetimi mjekësor është i detyrueshëm.",
    });
  }

  const supabase = await serverSupabaseClient(event);
  const { data: profile, error: profileError } = await supabase
    .from("profiles")
    .select("id, full_name, email, phone")
    .eq("id", authUser.sub)
    .single();
  if (profileError || !profile)
    throw createError({
      statusCode: 400,
      statusMessage: profileError?.message || "Profili nuk u gjet.",
    });

  const { admin: workflowAdmin, actor } = await hrActor(event);
  if (
    !["annual", "sick", "unpaid", "other"].includes(body.leaveType) ||
    !body.reason?.trim() ||
    body.endDate <= body.startDate
  )
    throw createError({
      statusCode: 400,
      message: "Plotëso llojin, arsyen dhe datën e kthimit pas fillimit.",
    });
  const { data: overlap, error: overlapError } = await workflowAdmin
    .from("leave_requests")
    .select("id")
    .eq("employee_id", actor.id)
    .eq("status", "approved")
    .lt("start_date", body.endDate)
    .gt("end_date", body.startDate)
    .limit(1);
  if (overlapError)
    throw createError({
      statusCode: 400,
      message: "Periudha nuk mund të verifikohet.",
    });
  if (overlap?.length)
    throw createError({
      statusCode: 409,
      message: "Ke tashmë pushim të aprovuar në këtë periudhë.",
    });
  const requestId = crypto.randomUUID();
  let path: string | null = null;
  if (certificate?.data?.length) {
    const b = certificate.data;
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
    if (!mime || b.length > 10 * 1024 * 1024)
      throw createError({
        statusCode: 400,
        message: "Dëshmia duhet të jetë PDF, JPG ose PNG deri në 10MB.",
      });
    path = `${requestId}/${(certificate.filename || "certificate").replace(/[^a-zA-Z0-9._-]/g, "-")}`;
    const { error: uploadError } = await workflowAdmin.storage
      .from("medical-certificates")
      .upload(path, b, { contentType: mime, upsert: false });
    if (uploadError)
      throw createError({
        statusCode: 400,
        message: "Dëshmia nuk u ngarkua.",
      });
  }
  const { error: insertError } = await workflowAdmin
    .from("leave_requests")
    .insert({
      id: requestId,
      employee_id: actor.id,
      email: body.email || profile.email || authUser.email,
      phone: body.phone || profile.phone || null,
      leave_type: body.leaveType,
      start_date: body.startDate,
      end_date: body.endDate,
      reason: body.reason.trim(),
      medical_certificate_path: path,
    });
  if (insertError) {
    if (path)
      await workflowAdmin.storage.from("medical-certificates").remove([path]);
    throw createError({ statusCode: 400, message: insertError.message });
  }
  await scheduleHrEmails(event, { kind: "leave", sourceId: requestId });
  return { success: true, id: requestId };
});
