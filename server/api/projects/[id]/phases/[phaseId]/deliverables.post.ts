import { phaseContext } from "../../../../../utils/lifecycle";
import {
  optionalText,
  requireDirector,
  strategyDbError,
} from "../../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, phaseId } = await phaseContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("lifecycle_add_deliverable", {
    p_actor: actor.id,
    p_phase: phaseId,
    p_title: optionalText(body?.title, 200, "Dorëzimi") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
