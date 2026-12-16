import { CHANNELS } from "../../../shared/utils/commercial";
import { CURRENCIES } from "../../../shared/utils/finance";
import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalText,
  optionalUuid,
  requireDirector,
  requiredUuid,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";

/** New market, plan, campaign or subscription. Director only. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const type = oneOf(
    body?.type,
    ["market", "plan", "campaign", "subscription"] as const,
    "llojin",
  );
  const call = () => {
    if (type === "market")
      return admin.rpc("crm_save_market", {
        p_actor: actor.id,
        p_name: optionalText(body?.name, 80, "Emri") as string,
      });
    if (type === "subscription")
      return admin.rpc("crm_start_subscription", {
        p_actor: actor.id,
        p_customer: requiredUuid(body?.customerId, "Klienti"),
        p_plan: requiredUuid(body?.planId, "Plani"),
        p_started: optionalDate(body?.startedOn, "Data") as string,
      });
    if (type === "plan")
      return admin.rpc("crm_save_plan", {
        p_actor: actor.id,
        p_data: {
          name: optionalText(body?.name, 80, "Emri"),
          project_id: requiredUuid(body?.projectId, "Produkti"),
          market_id: optionalUuid(body?.marketId, "Tregu"),
          price_monthly: optionalNumber(body?.price, "Çmimi"),
          currency: oneOf(body?.currency, CURRENCIES, "monedhën"),
        },
      });
    return admin.rpc("crm_save_campaign", {
      p_actor: actor.id,
      p_id: null as unknown as string,
      p_data: {
        name: optionalText(body?.name, 120, "Emri"),
        project_id: optionalUuid(body?.projectId, "Produkti"),
        market_id: optionalUuid(body?.marketId, "Tregu"),
        channel: oneOf(body?.channel, Object.keys(CHANNELS), "kanalin"),
        starts_on: optionalDate(body?.startsOn, "Fillimi"),
        ends_on: optionalDate(body?.endsOn, "Mbarimi"),
        spend: optionalNumber(body?.spend, "Shpenzimi"),
        currency: oneOf(body?.currency, CURRENCIES, "monedhën"),
      },
    });
  };
  const { data, error } = await call();
  if (error) strategyDbError(error);
  return data;
});
