import {
  requiredUuid,
  requireDirector,
  strategyContext,
  strategyDbError,
} from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const { data, error } = await admin.rpc("work_delete_template", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Shablloni"),
  });
  if (error) strategyDbError(error);
  return data;
});
