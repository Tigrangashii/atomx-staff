import { CURRENCIES } from "../../../shared/utils/finance";
import { LANGUAGES } from "../../../shared/utils/invoices";
import { financeContext } from "../../utils/finance";
import {
  oneOf,
  optionalDate,
  optionalNumber,
  optionalText,
  optionalUuid,
  requiredUuid,
  revisionOf,
  strategyDbError,
} from "../../utils/strategy";

/** Creates a draft, or changes one when an id is given. Nothing is numbered yet. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const body = await readBody(event);
  const id = optionalUuid(body?.id, "Fatura");
  const lines = body?.lines;
  if (!Array.isArray(lines) || lines.length > 40)
    throw createError({ statusCode: 400, message: "Rreshta të pavlefshëm." });
  const { data, error } = await admin.rpc("invoice_save_draft", {
    p_actor: actor.id,
    p_id: id as string,
    p_expected_revision: id ? revisionOf(body?.revision) : 0,
    p_data: {
      project_id: requiredUuid(body?.projectId, "Projekti"),
      client_name: optionalText(body?.clientName, 200, "Klienti"),
      client_address: optionalText(body?.clientAddress, 500, "Adresa"),
      client_tax_id: optionalText(body?.clientTaxId, 80, "Numri fiskal"),
      client_business_id: optionalText(
        body?.clientBusinessId,
        80,
        "Numri i biznesit",
      ),
      client_phone: optionalText(body?.clientPhone, 60, "Telefoni"),
      client_contact: optionalText(body?.clientContact, 200, "Përfaqësuesi"),
      supply_date: optionalDate(body?.supplyDate, "Data e furnizimit"),
      discount: optionalNumber(body?.discount, "Zbritja") ?? 0,
      payment_method: optionalText(body?.paymentMethod, 80, "Mënyra e pagesës"),
      summary: optionalText(body?.summary, 600, "Përmbledhja"),
      language: oneOf(body?.language, Object.keys(LANGUAGES), "gjuhën"),
      currency: oneOf(body?.currency, CURRENCIES, "monedhën"),
      issue_date: optionalDate(body?.issueDate, "Data e faturës"),
      due_date: optionalDate(body?.dueDate, "Afati"),
      vat_percent: optionalNumber(body?.vatPercent, "TVSH") ?? 0,
      notes: optionalText(body?.notes, 1500, "Shënimet"),
      lines: lines.map((l: any) => ({
        description: optionalText(l?.description, 400, "Përshkrimi"),
        unit: optionalText(l?.unit, 20, "Njësia"),
        quantity: optionalNumber(l?.quantity, "Sasia"),
        unit_price: optionalNumber(l?.unitPrice, "Çmimi"),
      })),
    },
  });
  if (error) strategyDbError(error);
  return data;
});
