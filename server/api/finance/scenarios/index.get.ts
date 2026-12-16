import { financeContext } from "../../../utils/finance";

export default defineEventHandler(async (event) => {
  const { admin } = await financeContext(event);
  const [scenarios, projects, balance, company] = await Promise.all([
    admin
      .from("finance_scenarios")
      .select(
        "id,name,project_id,currency,horizon,assumptions,variants,revision,updated_at",
      )
      .eq("archived", false)
      .order("updated_at", { ascending: false }),
    admin.from("projects").select("id,name").order("name"),
    admin
      .from("finance_cash_balances")
      .select("as_of,amount,currency")
      .order("as_of", { ascending: false })
      .limit(1),
    admin
      .from("company_profile")
      .select("reporting_currency")
      .eq("id", 1)
      .maybeSingle(),
  ]);
  if (scenarios.error || projects.error || balance.error || company.error)
    throw createError({ statusCode: 503, message: "Skenarët nuk u ngarkuan." });
  return {
    scenarios: scenarios.data,
    projects: projects.data,
    // An actual figure, offered as a starting point and labelled as such.
    balance: balance.data[0] || null,
    currency: company.data?.reporting_currency || "EUR",
  };
});
