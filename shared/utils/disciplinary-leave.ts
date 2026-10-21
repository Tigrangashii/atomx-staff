/** Validate historical/manual fields only. New issuance derives suspension days from dates. */
export function isDisciplinaryDeductionDays(value: unknown): boolean {
  return (
    value === undefined ||
    (typeof value === "number" &&
      Number.isInteger(value) &&
      value >= 0 &&
      value <= 365)
  );
}

export function annualLeaveBalance(
  entitlement: number,
  used: number,
  deductions: number,
) {
  const remaining = entitlement - used - deductions;
  return { remaining, compensationDays: Math.max(0, -remaining) };
}

export interface DisciplinaryDeductionTotal {
  employee_id: string;
  days: number;
}

/** Inclusive dates; UTC arithmetic avoids daylight-saving changes. */
export function disciplinaryPeriodDays(
  start: string,
  end: string,
): number | null {
  const parse = (value: string) => {
    if (
      !/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(value) ||
      value.startsWith("0000-")
    )
      return NaN;
    const date = new Date(`${value}T00:00:00Z`);
    return Number.isFinite(date.getTime()) &&
      date.toISOString().slice(0, 10) === value
      ? date.getTime()
      : NaN;
  };
  const first = parse(start),
    last = parse(end);
  if (
    !Number.isFinite(first) ||
    !Number.isFinite(last) ||
    last < first ||
    last - first > 365 * 86400000
  )
    return null;
  let days = 0;
  for (let date = first; date <= last; date += 86400000) {
    const weekday = new Date(date).getUTCDay();
    if (weekday !== 0 && weekday !== 6) days++;
  }
  return days;
}
