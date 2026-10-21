import { hrActor, hrDbError, scheduleHrEmails } from "../../utils/hr";
import {
  isEquipmentPeriod,
  isEquipmentSelection,
} from "../../../shared/utils/equipment";
export default defineEventHandler(async (event) => {
  const { admin, actor } = await hrActor(event);
  const body = await readBody(event);
  if (!["equipment", "disciplinary"].includes(body?.kind))
    throw createError({ statusCode: 400, message: "Lloj i pavlefshëm." });
  if (
    body.kind === "equipment" &&
    body.details &&
    Object.hasOwn(body.details, "equipment_types") &&
    !isEquipmentSelection(body.details.equipment_types)
  )
    throw createError({
      statusCode: 400,
      message: "Zgjidh së paku një pajisje të vlefshme, pa përsëritje.",
    });
  if (
    body.kind === "equipment" &&
    body.details &&
    (Object.hasOwn(body.details, "pickup_date") ||
      Object.hasOwn(body.details, "return_date")) &&
    !isEquipmentPeriod(body.details)
  )
    throw createError({
      statusCode: 400,
      message:
        "Plotëso datën e marrjes dhe kthimit. Kthimi nuk mund të jetë para marrjes.",
    });
  if (body.kind === "disciplinary" && actor.role !== "manager")
    throw createError({
      statusCode: 403,
      message: "Vetëm HR cakton masën disiplinore.",
    });
  const { data, error } =
    body.kind === "disciplinary"
      ? await admin.rpc("hr_issue_disciplinary", {
          p_actor: actor.id,
          p_details: body.details || {},
        })
      : await admin.rpc("hr_create_case", {
          p_actor: actor.id,
          p_kind: body.kind,
          p_details: body.details || {},
        });
  if (error && ["PGRST202", "42883"].includes(error.code))
    throw createError({
      statusCode: 503,
      message:
        "Migrimi i caktimit direkt nga HR nuk është instaluar. Masa nuk u ruajt.",
    });
  if (error) hrDbError(error);
  await scheduleHrEmails(event, { caseId: data!.id, revision: data!.revision });
  return data;
});
