import Anthropic from "@anthropic-ai/sdk";
import type { H3Event } from "h3";
import {
  assistantAnswer,
  assistantData,
  DEFAULT_MODEL,
  invoiceSummary,
  openRouterClient,
  riskRegisterSummary,
  type InvoiceRow,
  type RegisterRisk,
} from "../../shared/utils/assistant";
import { requireDirector, strategyContext } from "./strategy";

const PER_HOUR = 20;

/** Director only, key present, and not more than PER_HOUR questions an hour. */
export async function assistantGate(event: H3Event) {
  const { admin, actor } = await strategyContext(event);
  requireDirector(actor);
  const config = useRuntimeConfig(event);
  const apiKey = String(config.openrouterApiKey || "");
  const model = String(config.openrouterModel || DEFAULT_MODEL);
  if (!apiKey)
    throw createError({
      statusCode: 503,
      message: "AXI (AtomX Intelligence) nuk është konfiguruar.",
    });
  const recent = await admin
    .from("ai_requests")
    .select("id", { count: "exact", head: true })
    .eq("actor_id", actor.id)
    .gte("created_at", new Date(Date.now() - 3_600_000).toISOString());
  if (recent.error)
    throw createError({ statusCode: 503, message: "Pyetja nuk u dërgua." });
  if ((recent.count || 0) >= PER_HOUR)
    throw createError({
      statusCode: 429,
      message: `Kufiri është ${PER_HOUR} pyetje në orë. Provo më vonë.`,
    });
  return { admin, actor, apiKey, model };
}

/**
 * What the AI is told: the Director's panel, the team, open invoices and the
 * open risks. Picked field by field in assistantData; nothing else leaves.
 */
export async function loadAssistantData(event: H3Event, admin: any) {
  const [dashboard, team] = await Promise.all([
    event.$fetch("/api/management/dashboard"),
    event.$fetch("/api/capacity"),
  ]);
  const since = new Date(Date.now() - 60 * 86_400_000)
    .toISOString()
    .slice(0, 10);
  const [entries, risks, projects, people] = await Promise.all([
    admin
      .from("finance_entries")
      .select(
        "kind,stage,amount,currency,entry_date,due_date,paid_on,counterparty,invoice_number,project_id, payments:finance_payments(amount,paid_on)",
      )
      .or(`stage.eq.invoiced,and(stage.eq.paid,paid_on.gte.${since})`)
      .limit(500),
    admin.from("risks").select("*").limit(500),
    admin.from("projects").select("id,name").eq("is_active", true),
    admin.from("profiles").select("id,full_name").eq("is_active", true),
  ]);
  if (entries.error || risks.error || projects.error || people.error)
    throw createError({
      statusCode: 503,
      message: "Të dhënat nuk u ngarkuan.",
    });
  const names = Object.fromEntries(
    people.data.map((p: any) => [p.id, p.full_name || ""]),
  );
  const today = (dashboard as any).today as string;
  return {
    data: assistantData(dashboard as any, team as any, {
      invoices: invoiceSummary(
        entries.data as InvoiceRow[],
        projects.data,
        today,
      ),
      riskRegister: riskRegisterSummary(
        risks.data as RegisterRisk[],
        names,
        projects.data,
      ),
    }),
    projects: projects.data as { id: string; name: string }[],
    riskTitles: (risks.data as { title: string }[]).map((r) => r.title),
    asOf: new Date().toISOString(),
  };
}

/** Logs the question first, calls the model, records the answer. */
export async function askModel(
  admin: any,
  actorId: string,
  apiKey: string,
  model: string,
  label: string,
  request: ReturnType<
    typeof import("../../shared/utils/assistant").assistantRequest
  >,
) {
  // Recorded before sending: nothing leaves without a trace.
  const log = await admin
    .from("ai_requests")
    .insert({ actor_id: actorId, question: label })
    .select("id")
    .single();
  if (log.error)
    throw createError({ statusCode: 503, message: "Pyetja nuk u dërgua." });

  const client = new Anthropic({
    ...openRouterClient(apiKey),
    timeout: 90_000,
    maxRetries: 1,
  });
  let message;
  try {
    message = await client.messages.stream(request).finalMessage();
  } catch (error) {
    if (error instanceof Anthropic.AuthenticationError)
      throw createError({
        statusCode: 503,
        message: "Çelësi i API-së nuk pranohet nga OpenRouter.",
      });
    if (error instanceof Anthropic.APIError && error.status === 402)
      throw createError({
        statusCode: 503,
        message: "Llogaria te OpenRouter nuk ka kredit të mjaftueshëm.",
      });
    if (error instanceof Anthropic.RateLimitError)
      throw createError({
        statusCode: 429,
        message: "OpenRouter ka shumë kërkesa tani. Provo pas pak.",
      });
    if (error instanceof Anthropic.NotFoundError)
      throw createError({
        statusCode: 503,
        message: `Modeli "${model}" nuk gjendet te OpenRouter. Kontrollo OPENROUTER_MODEL.`,
      });
    console.error(
      "assistant request failed",
      error instanceof Anthropic.APIError ? error.status : error,
    );
    throw createError({
      statusCode: 502,
      message: "AI nuk u përgjigj. Provo përsëri.",
    });
  }

  const answer = assistantAnswer(message);
  const saved = await admin
    .from("ai_requests")
    .update({
      answer: answer?.text.slice(0, 40000) ?? null,
      model: message.model,
      input_tokens: message.usage.input_tokens,
      output_tokens: message.usage.output_tokens,
    })
    .eq("id", log.data.id);
  if (saved.error) console.error("assistant answer not recorded");
  return answer;
}
