import { financeContext } from "../../utils/finance";
import { optionalText, strategyDbError } from "../../utils/strategy";

/** The company details printed on every invoice. */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await financeContext(event);
  const body = await readBody(event);
  const text = (key: string, max: number, label: string) =>
    optionalText(body?.[key], max, label);
  const { data, error } = await admin.rpc("invoice_save_issuer", {
    p_actor: actor.id,
    p_data: {
      legal_name: text("legalName", 200, "Emri i kompanisë"),
      address: text("address", 500, "Adresa"),
      tax_id: text("taxId", 80, "Numri fiskal"),
      vat_id: text("vatId", 80, "Numri i TVSH-së"),
      bank_name: text("bankName", 120, "Banka"),
      iban: text("iban", 60, "IBAN"),
      bic: text("bic", 30, "BIC"),
      email: text("email", 200, "Email"),
      phone: text("phone", 60, "Telefoni"),
      number_prefix: text("numberPrefix", 6, "Prefiksi"),
    },
  });
  if (error) strategyDbError(error);
  return data;
});
