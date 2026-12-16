import { CURRENCIES } from "../../../shared/utils/finance";
import {
  oneOf,
  optionalNumber,
  requiredUuid,
  requireDirector,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";

/** Monthly employment cost; an empty amount removes it. Director only. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const cost = optionalNumber(body?.monthlyCost, "Kostoja");
  const { data, error } = await admin.rpc("capacity_set_cost", {
    p_actor: actor.id,
    p_profile: requiredUuid(body?.profileId, "Punonjësi"),
    p_cost: cost as number,
    p_currency: (cost === null
      ? null
      : oneOf(body?.currency, CURRENCIES, "monedhën")) as string,
  });
  if (error) strategyDbError(error);
  return data;
});
