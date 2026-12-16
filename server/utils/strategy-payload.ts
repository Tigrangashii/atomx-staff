import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalText,
  optionalUuid,
  requiredUuid,
} from "./strategy";

/** Shape-check objective input; business rules are enforced again in SQL. */
export function objectivePayload(body: any) {
  const confidence = optionalNumber(body?.confidence, "Besueshmëria");
  if (confidence !== null && (confidence < 0 || confidence > 1))
    throw createError({
      statusCode: 400,
      message: "Besueshmëria duhet të jetë nga 0 deri 100%.",
    });
  return {
    period_id: requiredUuid(body?.periodId, "Periudhën"),
    parent_id: optionalUuid(body?.parentId, "Objektivi prind"),
    level: oneOf(
      body?.level,
      ["company", "department", "product", "individual"] as const,
      "nivelin",
    ),
    department_id: optionalUuid(body?.departmentId, "Departamenti"),
    project_id: optionalUuid(body?.projectId, "Projekti"),
    owner_id: requiredUuid(body?.ownerId, "Përgjegjësin"),
    title: optionalText(body?.title, 200, "Titulli"),
    description: optionalText(body?.description, 4000, "Përshkrimi"),
    confidence,
  };
}

export function keyResultPayload(body: any) {
  return {
    objective_id: optionalUuid(body?.objectiveId, "Objektivi"),
    owner_id: requiredUuid(body?.ownerId, "Përgjegjësin"),
    title: optionalText(body?.title, 200, "Titulli"),
    metric_kind: oneOf(
      body?.metricKind,
      ["number", "percent", "currency"] as const,
      "llojin e metrikës",
    ),
    unit: optionalText(body?.unit, 30, "Njësia"),
    currency: body?.currency
      ? oneOf(body.currency, ["EUR", "CHF", "USD"] as const, "monedhën")
      : null,
    direction: oneOf(
      body?.direction,
      ["increase", "decrease", "at_least", "at_most"] as const,
      "drejtimin",
    ),
    baseline: optionalNumber(body?.baseline, "Vlera bazë"),
    target: optionalNumber(body?.target, "Synimi"),
    due_on: optionalDate(body?.dueOn, "Afati"),
    weight: optionalNumber(body?.weight, "Pesha") ?? 1,
    status: body?.status
      ? oneOf(body.status, ["active", "cancelled"] as const, "statusin")
      : "active",
  };
}
