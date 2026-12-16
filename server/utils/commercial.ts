import { CURRENCIES } from "../../shared/utils/finance";
import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalText,
  optionalUuid,
} from "./strategy";

export function leadPayload(body: Record<string, unknown> | undefined) {
  return {
    name: optionalText(body?.name, 160, "Emri"),
    contact_name: optionalText(body?.contactName, 160, "Kontakti"),
    email: optionalText(body?.email, 200, "Email"),
    phone: optionalText(body?.phone, 60, "Telefoni"),
    project_id: optionalUuid(body?.projectId, "Produkti"),
    market_id: optionalUuid(body?.marketId, "Tregu"),
    campaign_id: optionalUuid(body?.campaignId, "Fushata"),
    owner_id: optionalUuid(body?.ownerId, "Përgjegjësi"),
    value_monthly: optionalNumber(body?.valueMonthly, "Vlera"),
    currency: oneOf(body?.currency ?? "EUR", CURRENCIES, "monedhën"),
    next_step: optionalText(body?.nextStep, 500, "Hapi i radhës"),
    next_step_on: optionalDate(body?.nextStepOn, "Data"),
  };
}
