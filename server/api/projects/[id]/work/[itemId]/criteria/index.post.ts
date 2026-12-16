import {
  optionalText,
  strategyDbError,
} from "../../../../../../utils/strategy";
import { workContext } from "../../../../../../utils/work";

export default defineEventHandler(async (event) => {
  const { admin, actor, itemId } = await workContext(event);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("work_set_criterion", {
    p_actor: actor.id,
    p_item: itemId,
    p_criterion: null as unknown as string,
    p_title: optionalText(body?.title, 300, "Kriteri") as string,
    p_mandatory: body?.mandatory !== false,
    p_met: false,
  });
  if (error) strategyDbError(error);
  return data;
});
