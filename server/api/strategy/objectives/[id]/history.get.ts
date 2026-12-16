import {
  requireDirector,
  requiredUuid,
  strategyContext,
} from "../../../../utils/strategy";

/** Append-only audit trail of an objective, its key results and measurements. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const id = requiredUuid(getRouterParam(event, "id"), "Objektivin");
  const krResult = await admin
    .from("key_results")
    .select("id,title")
    .eq("objective_id", id);
  if (krResult.error)
    throw createError({ statusCode: 503, message: "Historia nuk u ngarkua." });
  const krIds = (krResult.data || []).map((k) => k.id);
  const mResult = krIds.length
    ? await admin
        .from("key_result_measurements")
        .select("id,key_result_id")
        .in("key_result_id", krIds)
    : { data: [], error: null };
  if (mResult.error)
    throw createError({ statusCode: 503, message: "Historia nuk u ngarkua." });
  const entityIds = [id, ...krIds, ...(mResult.data || []).map((m) => m.id)];
  const { data, error } = await admin
    .from("business_events")
    .select(
      "id,entity_type,entity_id,action,actor_name,reason,details,created_at",
    )
    .in("entity_id", entityIds)
    .order("created_at", { ascending: false })
    .limit(200);
  if (error)
    throw createError({ statusCode: 503, message: "Historia nuk u ngarkua." });
  const krTitles = Object.fromEntries(
    (krResult.data || []).map((k) => [k.id, k.title]),
  );
  const measurementKr = Object.fromEntries(
    (mResult.data || []).map((m) => [m.id, m.key_result_id]),
  );
  return (data || []).map((e) => ({
    id: e.id,
    entityType: e.entity_type,
    action: e.action,
    actorName: e.actor_name,
    reason: e.reason,
    createdAt: e.created_at,
    subject:
      e.entity_type === "key_result"
        ? krTitles[e.entity_id]
        : e.entity_type === "key_result_measurement"
          ? krTitles[measurementKr[e.entity_id]]
          : null,
  }));
});
