import { serverSupabaseClient } from "#supabase/server";
import {
  pipelineSummary,
  salesMetrics,
} from "../../../shared/utils/commercial";
import type { Currency } from "../../../shared/utils/finance";
import { todayInBudapest } from "../../../shared/utils/okr";
import { namesOf } from "../../utils/project-access";
import { strategyContext } from "../../utils/strategy";

/**
 * The Director sees all of sales; anyone else sees the leads assigned to them
 * (RLS). Names of products are resolved for the rows they can see.
 */
export default defineEventHandler(async (event) => {
  const { admin, actor } = await strategyContext(event);
  const client = await serverSupabaseClient(event);
  const canManage = actor.role === "owner";
  const today = todayInBudapest();
  const fail = () =>
    createError({ statusCode: 503, message: "Shitjet nuk u ngarkuan." });

  const [leads, markets, projects] = await Promise.all([
    client
      .from("crm_leads")
      .select("*")
      .order("updated_at", { ascending: false })
      .limit(1000),
    client.from("crm_markets").select("id,name").order("name"),
    admin
      .from("projects")
      .select("id,name")
      .eq("is_active", true)
      .order("name"),
  ]);
  if (leads.error || markets.error || projects.error) throw fail();
  const leadList = leads.data.map((l) => ({
    ...l,
    value_monthly: l.value_monthly === null ? null : Number(l.value_monthly),
  }));

  const base = {
    actorId: actor.id,
    canManage,
    today,
    leads: leadList,
    markets: markets.data,
    projects: canManage
      ? projects.data
      : projects.data.filter((p) =>
          leadList.some((l) => l.project_id === p.id),
        ),
    pipeline: pipelineSummary(leadList as never),
  };
  if (!canManage)
    return {
      ...base,
      staff: [],
      people: await namesOf(
        admin,
        leadList.map((l) => l.owner_id),
      ),
      plans: [],
      campaigns: [],
      customers: [],
      metrics: [],
      reporting: "EUR",
    };

  const results = await Promise.all([
    client.from("crm_plans").select("*").order("name"),
    client
      .from("crm_campaigns")
      .select("*")
      .order("starts_on", { ascending: false }),
    client
      .from("crm_customers")
      .select("*")
      .order("since", { ascending: false }),
    client.from("crm_subscriptions").select("*").order("started_on"),
    client.from("fx_rates").select("currency,rate_date,eur_per_unit"),
    client
      .from("company_profile")
      .select("reporting_currency")
      .eq("id", 1)
      .maybeSingle(),
    admin
      .from("profiles")
      .select("id,full_name")
      .eq("is_active", true)
      .order("full_name"),
    client.from("crm_customer_items").select("*").order("created_at"),
  ]);
  if (results.some((r) => r.error)) throw fail();
  const [
    plans,
    campaigns,
    customers,
    subscriptions,
    rates,
    company,
    staff,
    care,
  ] = results.map((r) => r.data) as any[];
  const reporting = (company?.reporting_currency || "EUR") as Currency;
  const subs = subscriptions.map((s: any) => ({
    ...s,
    price_monthly: Number(s.price_monthly),
  }));
  const campaignList = campaigns.map((c: any) => ({
    ...c,
    spend: c.spend === null ? null : Number(c.spend),
  }));

  return {
    ...base,
    reporting,
    staff,
    people: Object.fromEntries(
      staff.map((s: any) => [s.id, s.full_name || "Pa emër"]),
    ) as Record<string, string>,
    plans: plans.map((p: any) => ({
      ...p,
      price_monthly: Number(p.price_monthly),
    })),
    campaigns: campaignList.map((c: any) => {
      const own = leadList.filter((l) => l.campaign_id === c.id);
      const won = customers.filter((x: any) => x.campaign_id === c.id).length;
      return {
        ...c,
        leads: own.length,
        customers: won,
        costPerCustomer:
          c.spend !== null && won
            ? Math.round((c.spend / won) * 100) / 100
            : null,
      };
    }),
    customers: customers.map((c: any) => ({
      ...c,
      subscriptions: subs.filter((s: any) => s.customer_id === c.id),
      items: care.filter((i: any) => i.customer_id === c.id),
    })),
    metrics: salesMetrics({
      subscriptions: subs,
      customers,
      campaigns: campaignList,
      rates: rates.map((r: any) => ({
        ...r,
        eur_per_unit: Number(r.eur_per_unit),
      })),
      reporting,
      today,
    }),
  };
});
