import { phaseContext } from "../../../../../utils/lifecycle";
import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalText,
  optionalUuid,
  requireDirector,
  revisionOf,
  strategyDbError,
} from "../../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, phaseId } = await phaseContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const budget = optionalNumber(body?.approvedBudget, "Buxheti");
  const cost = optionalNumber(body?.actualCost, "Kostoja");
  const { data, error } = await admin.rpc("lifecycle_save_phase", {
    p_actor: actor.id,
    p_phase: phaseId,
    p_expected_revision: revisionOf(body?.revision),
    p_data: {
      name: optionalText(body?.name, 160, "Emri i fazës"),
      owner_id: optionalUuid(body?.ownerId, "Përgjegjësi"),
      planned_start: optionalDate(body?.plannedStart, "Fillimi"),
      planned_end: optionalDate(body?.plannedEnd, "Mbarimi"),
      entry_criteria: optionalText(body?.entryCriteria, 2000, "Hyrja"),
      exit_criteria: optionalText(body?.exitCriteria, 2000, "Dalja"),
      success_criteria: optionalText(body?.successCriteria, 2000, "Suksesi"),
      dependencies: optionalText(body?.dependencies, 2000, "Varësitë"),
      risks: optionalText(body?.risks, 2000, "Rreziqet"),
      approved_budget: budget,
      actual_cost: cost,
      currency:
        budget === null && cost === null
          ? null
          : oneOf(body?.currency, ["EUR", "CHF", "USD"] as const, "monedhën"),
    },
  });
  if (error) strategyDbError(error);
  return data;
});
