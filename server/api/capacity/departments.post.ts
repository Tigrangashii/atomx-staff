import { capacityContext } from "../../utils/capacity";
import { optionalText, strategyDbError } from "../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await capacityContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("capacity_save_department", {
    p_actor: actor.id,
    p_name: optionalText(body?.name, 80, "Emri") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
