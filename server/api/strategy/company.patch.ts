import {
  oneOf,
  optionalText,
  requireDirector,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("okr_save_company_profile", {
    p_actor: actor.id,
    p_expected_revision: revisionOf(body?.revision),
    p_vision: optionalText(body?.vision, 4000, "Vizioni"),
    p_mission: optionalText(body?.mission, 4000, "Misioni"),
    p_currency: oneOf(
      body?.reportingCurrency,
      ["EUR", "CHF", "USD"] as const,
      "monedhën raportuese",
    ),
  });
  if (error) strategyDbError(error);
  return data;
});
