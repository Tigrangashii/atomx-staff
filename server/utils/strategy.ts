import { serverSupabaseUser } from "#supabase/server";
import type { H3Event } from "h3";
import { hrAdmin, hrDbError } from "./hr";
import { requireActiveStaff } from "./staff-access";
import type { StaffRole } from "../../shared/types/hr";

export interface StrategyActor {
  id: string;
  role: StaffRole;
  full_name: string;
}

/** Verified session identity + active profile; never trust caller-supplied actors. */
export async function strategyContext(event: H3Event) {
  const user = await serverSupabaseUser(event).catch(() => null);
  if (!user?.sub)
    throw createError({ statusCode: 401, message: "Kyçu përsëri." });
  const admin = hrAdmin(event);
  const { data, error } = await admin
    .from("profiles")
    .select("id,role,full_name,is_active")
    .eq("id", user.sub)
    .maybeSingle();
  requireActiveStaff(data, error);
  return { admin, actor: data as unknown as StrategyActor };
}

export function requireDirector(actor: StrategyActor) {
  if (actor.role !== "owner")
    throw createError({
      statusCode: 403,
      message: "Vetëm Drejtori mund ta bëjë këtë veprim.",
    });
}

export function strategyDbError(error: {
  code?: string;
  message: string;
}): never {
  if (error.code === "22P02")
    throw createError({ statusCode: 400, message: "Të dhëna të pavlefshme." });
  if (error.code === "23514")
    throw createError({
      statusCode: 400,
      message: "Të dhënat nuk respektojnë rregullat e objektivit.",
    });
  hrDbError(error);
  throw createError({ statusCode: 400, message: error.message });
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DATE = /^\d{4}-\d{2}-\d{2}$/;

function bad(message: string): never {
  throw createError({ statusCode: 400, message });
}

export function optionalUuid(value: unknown, label: string): string | null {
  if (value === null || value === undefined || value === "") return null;
  if (typeof value !== "string" || !UUID.test(value))
    bad(`${label} nuk është i vlefshëm.`);
  return value;
}
export function requiredUuid(value: unknown, label: string): string {
  const id = optionalUuid(value, label);
  if (!id) bad(`Zgjidh ${label.toLocaleLowerCase("sq-AL")}.`);
  return id;
}
export function optionalText(value: unknown, max: number, label: string) {
  if (value === null || value === undefined) return null;
  if (typeof value !== "string" || value.length > max)
    bad(`${label} duhet të jetë tekst deri ${max} karaktere.`);
  return value.trim() || null;
}
export function optionalNumber(value: unknown, label: string): number | null {
  if (value === null || value === undefined || value === "") return null;
  if (typeof value !== "number" || !Number.isFinite(value))
    bad(`${label} duhet të jetë numër.`);
  return value;
}
export function optionalDate(value: unknown, label: string): string | null {
  if (value === null || value === undefined || value === "") return null;
  if (
    typeof value !== "string" ||
    !DATE.test(value) ||
    Number.isNaN(Date.parse(`${value}T00:00:00Z`))
  )
    bad(`${label} nuk është datë e vlefshme.`);
  return value;
}
export function revisionOf(value: unknown): number {
  if (!Number.isInteger(value) || (value as number) < 0)
    bad("Versioni i rekordit mungon. Rifresko faqen.");
  return value as number;
}
export function oneOf<T extends string>(
  value: unknown,
  allowed: readonly T[],
  label: string,
): T {
  if (typeof value !== "string" || !allowed.includes(value as T))
    bad(`Zgjidh ${label}.`);
  return value as T;
}
