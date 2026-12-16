import {
  requiredUuid,
  strategyContext,
  strategyDbError,
} from "../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const { data, error } = await admin.rpc("meeting_cancel", {
    p_actor: actor.id,
    p_id: requiredUuid(getRouterParam(event, "id"), "Takimi"),
  });
  if (error) strategyDbError(error);
  return data;
});
