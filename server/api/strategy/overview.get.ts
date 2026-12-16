import { serverSupabaseClient } from "#supabase/server";
import { optionalUuid, strategyContext } from "../../utils/strategy";
import {
  elapsedShare,
  keyResultProgress,
  latestVerified,
  objectiveHealth,
  objectiveProgress,
  todayInBudapest,
  type KeyResult,
  type Measurement,
  type Objective,
  type StrategyPeriod,
} from "../../../shared/utils/okr";

/**
 * Strategy read model. Rows are read with the caller's own session so RLS
 * decides visibility; the service client only resolves display names for ids
 * that the caller is already allowed to see.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const client = await serverSupabaseClient(event);
  const requestedPeriod = optionalUuid(getQuery(event).periodId, "Periudha");

  const [profileResult, periodsResult] = await Promise.all([
    client.from("company_profile").select("*").eq("id", 1).maybeSingle(),
    client
      .from("strategy_periods")
      .select("id,kind,label,starts_on,ends_on,parent_id")
      .order("starts_on", { ascending: false })
      .order("kind"),
  ]);
  if (profileResult.error || periodsResult.error)
    throw createError({
      statusCode: 503,
      message: "Strategjia nuk mund të ngarkohet. Provo përsëri.",
    });
  const periods = (periodsResult.data || []) as StrategyPeriod[];
  const today = todayInBudapest();
  const period =
    periods.find((p) => p.id === requestedPeriod) ||
    periods.find((p) => p.starts_on <= today && p.ends_on >= today) ||
    periods[0] ||
    null;

  let objectives: Objective[] = [];
  let keyResults: KeyResult[] = [];
  let measurements: Measurement[] = [];
  if (period) {
    const objResult = await client
      .from("objectives")
      .select("*")
      .eq("period_id", period.id)
      .order("created_at");
    if (objResult.error)
      throw createError({
        statusCode: 503,
        message: "Objektivat nuk u ngarkuan.",
      });
    objectives = objResult.data as unknown as Objective[];
    const objectiveIds = objectives.map((o) => o.id);
    if (objectiveIds.length) {
      const krResult = await client
        .from("key_results")
        .select("*")
        .in("objective_id", objectiveIds)
        .order("created_at");
      if (krResult.error)
        throw createError({
          statusCode: 503,
          message: "Key Results nuk u ngarkuan.",
        });
      keyResults = krResult.data as unknown as KeyResult[];
      const krIds = keyResults.map((k) => k.id);
      if (krIds.length) {
        const mResult = await client
          .from("key_result_measurements")
          .select("*")
          .in("key_result_id", krIds)
          .order("measured_on", { ascending: false })
          .order("submitted_at", { ascending: false });
        if (mResult.error)
          throw createError({
            statusCode: 503,
            message: "Matjet nuk u ngarkuan.",
          });
        measurements = mResult.data as unknown as Measurement[];
      }
    }
  }

  const elapsed = period
    ? elapsedShare(period.starts_on, period.ends_on, today)
    : 0;
  const krView = keyResults.map((kr) => {
    const own = measurements.filter((m) => m.key_result_id === kr.id);
    const latest = latestVerified(own);
    const current = latest ? Number(latest.value) : null;
    return {
      ...kr,
      baseline: kr.baseline === null ? null : Number(kr.baseline),
      target: Number(kr.target),
      weight: Number(kr.weight),
      current,
      currentOn: latest?.measured_on ?? null,
      progress: keyResultProgress(kr, current),
      pending: own.filter((m) => m.status === "submitted").length,
      measurements: own.map((m) => ({ ...m, value: Number(m.value) })),
    };
  });
  const objectiveView = objectives.map((objective) => {
    const krs = krView.filter((k) => k.objective_id === objective.id);
    const summary = objectiveProgress(
      krs.map((kr) => ({ kr, progress: kr.progress })),
    );
    return {
      ...objective,
      confidence:
        objective.confidence === null ? null : Number(objective.confidence),
      ...summary,
      health:
        objective.status === "active"
          ? objectiveHealth(summary.progress, elapsed)
          : null,
      keyResults: krs,
    };
  });

  // Names only for people referenced by rows the caller can see.
  const isDirector = actor.role === "owner";
  const peopleIds = new Set<string>();
  for (const o of objectives)
    for (const id of [o.owner_id, o.approved_by]) if (id) peopleIds.add(id);
  for (const k of keyResults) if (k.owner_id) peopleIds.add(k.owner_id);
  for (const m of measurements)
    for (const id of [m.submitted_by, m.reviewed_by]) if (id) peopleIds.add(id);
  const projectIds = [
    ...new Set(objectives.map((o) => o.project_id).filter(Boolean)),
  ] as string[];

  const [peopleResult, staffResult, deptResult, projectResult] =
    await Promise.all([
      peopleIds.size
        ? admin
            .from("profiles")
            .select("id,full_name")
            .in("id", [...peopleIds])
        : Promise.resolve({ data: [], error: null }),
      isDirector
        ? admin
            .from("profiles")
            .select("id,full_name,role")
            .eq("is_active", true)
            .order("full_name")
        : Promise.resolve({ data: [], error: null }),
      admin.from("departments").select("id,name").order("name"),
      isDirector
        ? admin.from("projects").select("id,name,is_active").order("name")
        : projectIds.length
          ? admin
              .from("projects")
              .select("id,name,is_active")
              .in("id", projectIds)
          : Promise.resolve({ data: [], error: null }),
    ]);
  if (
    peopleResult.error ||
    staffResult.error ||
    deptResult.error ||
    projectResult.error
  )
    throw createError({ statusCode: 503, message: "Emrat nuk u ngarkuan." });

  return {
    actor: { id: actor.id, role: actor.role },
    canManage: isDirector,
    company: profileResult.data,
    periods,
    period,
    today,
    elapsed,
    objectives: objectiveView,
    people: Object.fromEntries(
      (peopleResult.data || []).map((p) => [p.id, p.full_name]),
    ),
    staff: staffResult.data || [],
    departments: deptResult.data || [],
    projects: projectResult.data || [],
  };
});
