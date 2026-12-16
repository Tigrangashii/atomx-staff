import { optionalText, strategyDbError } from "../../../../../utils/strategy";
import { workContext } from "../../../../../utils/work";

export default defineEventHandler(async (event) => {
  const { admin, actor, itemId } = await workContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("work_add_comment", {
    p_actor: actor.id,
    p_item: itemId,
    p_body: optionalText(body?.body, 4000, "Komenti") as string,
  });
  if (error) strategyDbError(error);
  return data;
});
