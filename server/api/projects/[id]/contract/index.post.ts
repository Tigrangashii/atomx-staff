import { CURRENCIES } from "../../../../../shared/utils/finance";
import { projectContext } from "../../../../utils/project-access";
import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalText,
  requireDirector,
  revisionOf,
  strategyDbError,
} from "../../../../utils/strategy";

export default defineEventHandler(async (event) => {
  const { admin, actor, projectId } = await projectContext(event);
  requireDirector(actor);
  const body = await readBody(event);
  const { data, error } = await admin.rpc("contract_save", {
    p_actor: actor.id,
    p_project: projectId,
    p_expected_revision:
      body?.revision === undefined ? 0 : revisionOf(body.revision),
    p_data: {
      client_name: optionalText(body?.clientName, 200, "Klienti"),
      contract_value: optionalNumber(body?.contractValue, "Vlera"),
      currency: oneOf(body?.currency, CURRENCIES, "monedhën"),
      signed_on: optionalDate(body?.signedOn, "Data e nënshkrimit"),
      scope: optionalText(body?.scope, 4000, "Fushëveprimi"),
      estimated_hours: optionalNumber(body?.estimatedHours, "Orët"),
      estimated_cost: optionalNumber(body?.estimatedCost, "Kostoja"),
      warranty_until: optionalDate(body?.warrantyUntil, "Garancia"),
      maintenance_terms: optionalText(
        body?.maintenanceTerms,
        2000,
        "Mirëmbajtja",
      ),
    },
  });
  if (error) strategyDbError(error);
  return data;
});
