import {
  RISK_CATEGORIES,
  RISK_STATUSES,
} from "../../../shared/utils/management";
import { CURRENCIES } from "../../../shared/utils/finance";
import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalText,
  optionalUuid,
  requiredUuid,
  revisionOf,
  strategyContext,
  strategyDbError,
} from "../../utils/strategy";

/**
 * One endpoint for the four register actions. Who may do what is enforced by
 * the database functions.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const body = await readBody(event);
  const action = oneOf(
    body?.action,
    ["risk", "risk_status", "decision", "decide"] as const,
    "veprimin",
  );
  const id = optionalUuid(body?.id, "Rekordi");
  const revision = id ? revisionOf(body?.revision) : 0;
  const call = () => {
    if (action === "risk")
      return admin.rpc("gov_save_risk", {
        p_actor: actor.id,
        p_id: id as string,
        p_expected_revision: revision,
        p_data: {
          category: oneOf(
            body?.category,
            Object.keys(RISK_CATEGORIES),
            "kategorinë",
          ),
          title: optionalText(body?.title, 200, "Titulli"),
          description: optionalText(body?.description, 4000, "Përshkrimi"),
          project_id: optionalUuid(body?.projectId, "Projekti"),
          owner_id: optionalUuid(body?.ownerId, "Përgjegjësi"),
          probability: optionalNumber(body?.probability, "Gjasa"),
          impact: optionalNumber(body?.impact, "Ndikimi"),
          mitigation: optionalText(body?.mitigation, 4000, "Masat"),
          review_on: optionalDate(body?.reviewOn, "Data e rishikimit"),
        },
      });
    if (action === "risk_status")
      return admin.rpc("gov_set_risk_status", {
        p_actor: actor.id,
        p_id: requiredUuid(body?.id, "Rreziku"),
        p_expected_revision: revision,
        p_status: oneOf(body?.status, Object.keys(RISK_STATUSES), "statusin"),
        p_reason: optionalText(body?.reason, 1000, "Arsyeja") as string,
      });
    if (action === "decision") {
      const impact = optionalNumber(body?.financialImpact, "Ndikimi financiar");
      return admin.rpc("gov_save_decision", {
        p_actor: actor.id,
        p_id: id as string,
        p_expected_revision: revision,
        p_data: {
          title: optionalText(body?.title, 200, "Vendimi"),
          context: optionalText(body?.context, 4000, "Konteksti"),
          alternatives: optionalText(body?.alternatives, 4000, "Alternativat"),
          financial_impact: impact,
          currency:
            impact === null
              ? null
              : oneOf(body?.currency, CURRENCIES, "monedhën"),
          project_id: optionalUuid(body?.projectId, "Projekti"),
          owner_id: optionalUuid(body?.ownerId, "Përgjegjësi"),
          evidence_url: optionalText(body?.evidenceUrl, 500, "Lidhja"),
        },
      });
    }
    return admin.rpc("gov_decide", {
      p_actor: actor.id,
      p_id: requiredUuid(body?.id, "Vendimi"),
      p_expected_revision: revision,
      p_status: oneOf(
        body?.status,
        ["approved", "rejected"] as const,
        "vendimin",
      ),
      p_note: optionalText(body?.reason, 2000, "Shënimi") as string,
    });
  };
  const { data, error } = await call();
  if (error) strategyDbError(error);
  return data;
});
