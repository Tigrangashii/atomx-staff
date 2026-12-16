import { createError } from "h3";
import type { StaffRole } from "../../shared/types/hr";

/** Check database-owned activity/role, never JWT user_metadata or request fields. */
export function requireActiveStaff(
  profile: { role?: unknown; is_active?: unknown } | null | undefined,
  lookupError?: unknown,
): asserts profile is { role: StaffRole; is_active: true } {
  if (lookupError)
    throw createError({
      statusCode: 503,
      message: "Qasja nuk mund të verifikohet. Provo përsëri.",
    });
  if (
    profile?.is_active !== true ||
    typeof profile.role !== "string" ||
    !["owner", "manager", "user"].includes(profile.role)
  )
    throw createError({ statusCode: 403, message: "Nuk ke qasje." });
}
