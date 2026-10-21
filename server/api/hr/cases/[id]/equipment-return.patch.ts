import {
  hrActor,
  hrDbError,
  validId,
  scheduleHrEmails,
} from "../../../../utils/hr";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await hrActor(event);
  const body = await readBody(event);
  const id = validId(getRouterParam(event, "id"));
  if (
    !Number.isSafeInteger(body?.revision) ||
    body.revision < 1 ||
    !["submit", "confirm", "request_correction"].includes(body?.action) ||
    (body.comment !== undefined &&
      (typeof body.comment !== "string" || body.comment.length > 2000))
  )
    throw createError({
      statusCode: 400,
      message: "Veprim ose version i pavlefshëm.",
    });
  const submitting = body.action === "submit";
  if (!submitting && actor.role !== "manager")
    throw createError({
      statusCode: 403,
      message: "Vetëm HR verifikon pranimin e pajisjeve.",
    });
  const { data, error } = submitting
    ? await admin.rpc("hr_submit_equipment_return", {
        p_actor: actor.id,
        p_id: id,
        p_revision: body.revision,
        p_report: body.report,
      })
    : await admin.rpc("hr_review_equipment_return", {
        p_actor: actor.id,
        p_id: id,
        p_revision: body.revision,
        p_action: body.action,
        p_comment: body.comment || "",
      });
  if (error?.code === "PGRST202")
    throw createError({
      statusCode: 503,
      message:
        "Migrimi i ciklit të kthimit nuk është instaluar. Kontakto administratorin.",
    });
  if (error) hrDbError(error);
  await scheduleHrEmails(event, { caseId: data!.id, revision: data!.revision });
  return data;
});
