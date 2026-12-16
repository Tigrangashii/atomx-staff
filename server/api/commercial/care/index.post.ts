import {
  oneOf,
  optionalNumber,
  optionalText,
  requiredUuid,
  requireDirector,
  strategyContext,
  strategyDbError,
} from "../../../utils/strategy";

/** An onboarding step, a support request or a piece of feedback. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const rating = optionalNumber(body?.rating, "Vlerësimi");
  if (rating !== null && !Number.isInteger(rating))
    throw createError({
      statusCode: 400,
      message: "Vlerësimi është 1 deri 5.",
    });
  const { data, error } = await admin.rpc("crm_add_customer_item", {
    p_actor: actor.id,
    p_customer: requiredUuid(body?.customerId, "Klienti"),
    p_kind: oneOf(
      body?.kind,
      ["onboarding", "support", "feedback"] as const,
      "llojin",
    ),
    p_title: optionalText(body?.title, 200, "Përshkrimi") as string,
    p_rating: rating as number,
  });
  if (error) strategyDbError(error);
  return data;
});
