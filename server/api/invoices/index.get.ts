import { todayInBudapest } from "../../../shared/utils/okr";
import { financeContext } from "../../utils/finance";

/** Invoices, the company details they use, and the projects they can be for. */
export default defineEventHandler(async (event) => {
  const { admin } = await financeContext(event);
  const [invoices, settings, projects, contracts] = await Promise.all([
    admin
      .from("invoices")
      .select("*")
      .order("created_at", { ascending: false })
      .limit(500),
    admin.from("invoice_settings").select("*").eq("id", 1).maybeSingle(),
    admin
      .from("projects")
      .select("id,name")
      .eq("is_active", true)
      .order("name"),
    admin
      .from("project_contracts")
      .select("project_id,client_name,currency,contract_value"),
  ]);
  if (invoices.error || settings.error || projects.error || contracts.error)
    throw createError({ statusCode: 503, message: "Faturat nuk u ngarkuan." });

  const issuer = settings.data || {};
  const contract = new Map(
    (contracts.data as any[]).map((c) => [c.project_id, c]),
  );
  const name = new Map(
    (projects.data as any[]).map((p) => [p.id as string, p.name as string]),
  );
  const list = invoices.data as any[];
  // Issued money per project, so the form can show what is already invoiced.
  const invoiced = new Map<string, number>();
  for (const i of list)
    if (i.status === "issued")
      invoiced.set(
        i.project_id,
        (invoiced.get(i.project_id) || 0) + Number(i.total_amount),
      );
  return {
    today: todayInBudapest(),
    ready: Boolean(
      (issuer as any).legal_name &&
      (issuer as any).address &&
      (issuer as any).iban,
    ),
    issuer,
    projects: (projects.data as any[]).map((p) => {
      const c = contract.get(p.id);
      return {
        id: p.id as string,
        name: p.name as string,
        clientName: (c?.client_name as string) || "",
        currency: (c?.currency as string) || "EUR",
        contractValue: c ? Number(c.contract_value) : null,
        invoiced: Math.round((invoiced.get(p.id) || 0) * 100) / 100,
      };
    }),
    invoices: list.map((i) => ({
      ...i,
      vat_percent: Number(i.vat_percent),
      discount_amount: Number(i.discount_amount),
      net_amount: i.net_amount === null ? null : Number(i.net_amount),
      vat_amount: i.vat_amount === null ? null : Number(i.vat_amount),
      total_amount: i.total_amount === null ? null : Number(i.total_amount),
      projectName: name.get(i.project_id) || "—",
    })),
  };
});
