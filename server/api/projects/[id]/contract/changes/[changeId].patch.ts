import { projectContext } from "../../../../../utils/project-access";
import {
  oneOf,
  optionalDate,
  optionalText,
  requiredUuid,
  requireDirector,
  revisionOf,
  strategyDbError,
} from "../../../../../utils/strategy";

/** Record the client's answer to a change request. */
export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("contract_decide_change", {
    p_actor: actor.id,
    p_project: projectId,
    p_id: requiredUuid(getRouterParam(event, "changeId"), "Kërkesa"),
    p_expected_revision: revisionOf(body?.revision),
    p_status: oneOf(
      body?.status,
      ["approved", "rejected"] as const,
      "vendimin",
    ),
    p_client_approver: optionalText(
      body?.clientApprover,
      200,
      "Aprovuesi",
    ) as string,
    p_decided_on: optionalDate(body?.decidedOn, "Data") as string,
    p_note: optionalText(body?.note, 1000, "Shënimi") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
