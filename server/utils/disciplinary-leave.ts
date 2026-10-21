import { isDisciplinaryDeductionDays } from "../../shared/utils/disciplinary-leave";
import type { hrAdmin } from "./hr";

export async function checkDisciplinaryDeduction(
  admin: ReturnType<typeof hrAdmin>,
  kind: unknown,
  details: Record<string, unknown> | undefined,
) {
  if (kind !== "disciplinary") return;
  const days = details?.leave_deduction_days;
  if (!isDisciplinaryDeductionDays(days)) {
    throw createError({
      statusCode: 400,
      message:
        "Ditët e zbritjes duhet të jenë numër i plotë nga 0 deri në 365.",
    });
  }
  if (!days) return;
  const { error } = await admin
    .from("disciplinary_leave_deductions")
    .select("case_id")
    .limit(0);
  if (error)
    throw createError({
      statusCode: 503,
      message:
        "Migrimi i zbritjeve disiplinore nuk është instaluar. Kërkesa nuk u ruajt.",
    });
}
