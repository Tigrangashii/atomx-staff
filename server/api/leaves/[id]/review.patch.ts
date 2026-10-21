import {
  hrActor,
  hrDbError,
  scheduleHrEmails,
  validId,
} from "../../../utils/hr";
export default defineEventHandler(async (event) => {
  const { admin, actor } = await hrActor(event);
  const body = await readBody<{
    status: "approved" | "rejected";
    rejectionReason?: string | null;
    revision: number;
  }>(event);
  if (!["approved", "rejected"].includes(body.status))
    throw createError({ statusCode: 400, message: "Statusi nuk është valid." });
  if (!Number.isInteger(body.revision))
    throw createError({
      statusCode: 400,
      message: "Rifresko kërkesën para vendimit.",
    });
  const id = validId(getRouterParam(event, "id"));
  const { data: item, error: caseError } = await admin
    .from("hr_cases")
    .select("id,revision")
    .eq("kind", "leave")
    .eq("source_id", id)
    .single();
  if (caseError) hrDbError(caseError);
  const { data: decided, error: decisionError } = await admin.rpc(
    "hr_review_case",
    {
      p_actor: actor.id,
      p_id: item!.id,
      p_revision: body.revision,
      p_action: body.status === "approved" ? "approve" : "reject",
      p_comment: body.rejectionReason || "",
    },
  );
  if (decisionError) hrDbError(decisionError);
  await scheduleHrEmails(event, {
    caseId: decided!.id,
    revision: decided!.revision,
  });
  return { success: true };
});
