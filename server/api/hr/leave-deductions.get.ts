import { hrActor } from "../../utils/hr";
import type { DisciplinaryDeductionTotal } from "../../../shared/utils/disciplinary-leave";

export default defineEventHandler(
  async (event): Promise<DisciplinaryDeductionTotal[]> => {
    const { admin, actor } = await hrActor(event);
    const totals = new Map<string, number>();
    let offset = 0;
    while (true) {
      const query = admin
        .from("disciplinary_leave_deductions")
        .select("employee_id,days")
        .order("case_id")
        .range(offset, offset + 499);
      if (actor.role === "user") query.eq("employee_id", actor.id);
      const { data, error } = await query;
      if (error)
        throw createError({
          statusCode: 503,
          message:
            "Zbritjet disiplinore nuk u ngarkuan. Kontrollo migrimin para llogaritjes së bilancit.",
        });
      for (const row of data || []) {
        if (row.employee_id)
          totals.set(
            row.employee_id,
            (totals.get(row.employee_id) || 0) + row.days,
          );
      }
      if (!data || data.length < 500) break;
      offset += 500;
    }
    return [...totals].map(([employee_id, days]) => ({ employee_id, days }));
  },
);
