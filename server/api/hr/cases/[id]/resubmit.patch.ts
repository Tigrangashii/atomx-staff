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
  const { data: item, error: itemError } = await admin
    .from("hr_cases")
    .select("kind,details")
    .eq("id", id)
    .single();
  if (itemError) hrDbError(itemError);
  if (item?.kind === "disciplinary")
    throw createError({
      statusCode: 403,
      message: "Masat disiplinore nuk kanë ridërgim ose aprovim.",
    });
  const { data, error } = await admin.rpc("hr_resubmit_case", {
    p_actor: actor.id,
    p_id: id,
    p_revision: body?.revision,
    p_details: body?.details || {},
  });
  if (error) hrDbError(error);
  await scheduleHrEmails(event, { caseId: data!.id, revision: data!.revision });
  return data;
});
