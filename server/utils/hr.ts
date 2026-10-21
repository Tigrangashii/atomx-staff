import { serverSupabaseUser } from "#supabase/server";
import { createClient } from "@supabase/supabase-js";
import type { H3Event } from "h3";
import type { StaffRole } from "../../shared/types/hr";
import type { HrCase } from "../../shared/types/hr";
import { escapeHtml, renderAtomxEmail, sendBrevoEmail } from "./brevo";

export function hrAdmin(event: H3Event) {
  const config = useRuntimeConfig(event);
  if (!config.supabaseServiceRoleKey)
    throw createError({
      statusCode: 503,
      message: "Shërbimi i shqyrtimeve nuk është konfiguruar.",
    });
  return createClient(
    String(config.public.supabase.url),
    String(config.supabaseServiceRoleKey),
    { auth: { persistSession: false, autoRefreshToken: false } },
  );
}
export async function hrActor(event: H3Event) {
  const user = await serverSupabaseUser(event).catch(() => {
    throw createError({ statusCode: 401, message: "Kyçu përsëri." });
  });
  if (!user?.sub)
    throw createError({ statusCode: 401, message: "Kyçu përsëri." });
  const admin = hrAdmin(event);
  const { data, error } = await admin
    .from("profiles")
    .select("id,role,full_name,is_active")
    .eq("id", user.sub)
    .single();
  if (error || !data?.is_active)
    throw createError({ statusCode: 403, message: "Nuk ke qasje." });
  // Deployment prerequisite, not a feature toggle: never silently use the old process.
  const { error: schemaError } = await admin
    .from("disciplinary_documents")
    .select("id")
    .limit(0);
  if (schemaError)
    throw createError({
      statusCode: 503,
      message: "Migrimi i procesit të ri nuk është instaluar plotësisht.",
    });
  return {
    admin,
    actor: data as { id: string; role: StaffRole; full_name: string },
  };
}
export function hrDbError(error: { code?: string; message: string }) {
  const statusCode =
    error.code === "42501"
      ? 403
      : error.code === "P0002"
        ? 404
        : ["PT409", "23505", "23P01"].includes(error.code || "")
          ? 409
          : 400;
  throw createError({
    statusCode,
    message:
      error.code === "23P01"
        ? "Ekziston pushim i aprovuar në këtë periudhë."
        : error.message,
  });
}
export function validId(value: unknown): string {
  if (
    typeof value !== "string" ||
    !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
      value,
    )
  )
    throw createError({
      statusCode: 400,
      message: "Identifikues i pavlefshëm.",
    });
  return value;
}
type HrEmailTarget =
  | { caseId: string; revision: number }
  | { kind: "report" | "leave"; sourceId: string };

// One attempt for THIS saved event only. No queue, polling, delivery endpoint or automatic retry.
async function sendHrEventEmails(event: H3Event, target: HrEmailTarget) {
  const admin = hrAdmin(event);
  let caseId: string;
  let revision: number;
  if ("sourceId" in target) {
    const { data, error } = await admin
      .from("hr_cases")
      .select("id,revision")
      .eq("kind", target.kind)
      .eq("source_id", target.sourceId)
      .single();
    if (error || !data) throw new Error("Saved submission event not found");
    caseId = data.id;
    // Capture always starts at revision 1; do not email a later concurrent decision instead.
    revision = 1;
  } else {
    caseId = target.caseId;
    revision = target.revision;
  }
  const { data: saved, error } = await admin
    .from("hr_case_events")
    .select("id,actor_id,action,comment,snapshot")
    .eq("case_id", caseId)
    .eq("snapshot->>revision", String(revision))
    .in("action", [
      "submitted",
      "disciplinary_issued",
      "resubmitted",
      "start_review",
      "approve",
      "reject",
      "return",
      "escalate",
      "equipment_return_submitted",
      "equipment_return_correction",
      "equipment_return_confirmed",
    ])
    .order("created_at", { ascending: false })
    .limit(1)
    .maybeSingle();
  if (error || !saved) throw new Error("Saved review event not found");
  const item = saved.snapshot as HrCase;
  const { data: profiles, error: profileError } = await admin
    .from("profiles")
    .select("id,email,role")
    .eq("is_active", true)
    .not("email", "is", null);
  if (profileError) throw new Error("Email recipients could not be read");
  const titles: Record<string, string> = {
    report: "Raporti ditor",
    leave: "Kërkesa për pushim",
    equipment: "Kërkesa për pajisje",
    disciplinary: "Masa disiplinore",
  };
  const actions: Record<string, string> = {
    disciplinary_issued:
      "Ju është caktuar një masë disiplinore nga HR. Ju lutem shikoni Masat disiplinore për detaje",
    equipment_return_submitted: "Raporti i kthimit pret verifikimin e HR",
    equipment_return_correction: "Raporti i kthimit kërkon plotësim",
    equipment_return_confirmed: "HR konfirmoi pranimin e pajisjeve",
    approve: "Aprovuar",
    reject: "Refuzuar",
    return: "Kthyer për përmirësim",
    escalate: "Dërguar te Drejtori",
    resubmitted: "Ridërguar për shqyrtim",
    start_review: "Në shqyrtim",
    submitted: "Dorëzuar për shqyrtim",
  };
  const recipients = (profiles || []).filter(
    (p) =>
      p.id !== saved.actor_id &&
      (p.id === item.employee_id ||
        (["submitted", "resubmitted", "escalate"].includes(saved.action) &&
          p.role === (item.stage === "director" ? "owner" : "manager")) ||
        (item.kind === "disciplinary" &&
          saved.action === "return" &&
          p.role === "manager") ||
        (item.kind === "equipment" &&
          saved.action === "equipment_return_submitted" &&
          p.role === "manager")),
  );
  const title = saved.action.startsWith("equipment_return_")
    ? "Kthimi i pajisjeve"
    : titles[item.kind] || "AtomX Staff";
  const message =
    item.employee_name +
    ": " +
    actions[saved.action] +
    (saved.comment ? ". " + saved.comment : "");
  await Promise.allSettled(
    recipients.map((p) =>
      sendBrevoEmail(event, {
        emailType: "hr_workflow",
        recipient: p.email!,
        hrEventId: saved.id,
        dedupeKey: "hr-event:" + saved.id + ":" + p.id,
        subject: title,
        htmlContent: renderAtomxEmail({
          eyebrow: "AtomX Staff",
          title,
          intro: message,
          content:
            "<p>" +
            escapeHtml(
              "Hape AtomX Staff për detajet dhe historinë e vendimit.",
            ) +
            "</p>",
        }),
      }),
    ),
  );
}

export async function scheduleHrEmails(event: H3Event, target: HrEmailTarget) {
  // Saving the case, history and in-app notifications has already committed.
  const task = sendHrEventEmails(event, target).catch(() =>
    console.error("HR email attempt failed; saved request is unaffected."),
  );
  if ("waitUntil" in event && typeof event.waitUntil === "function")
    event.waitUntil(task);
  else await task;
}
