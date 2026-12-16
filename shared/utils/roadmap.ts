export const MILESTONE_STATUSES = {
  planned: "I planifikuar",
  in_progress: "Në proces",
  completed: "I arritur",
  cancelled: "I anuluar",
} as const;
export type MilestoneStatus = keyof typeof MILESTONE_STATUSES;

export interface RoadmapItem {
  id: string;
  title: string;
  status: MilestoneStatus;
  planned_date: string | null;
  actual_date: string | null;
  dependsOn: string[];
}

export interface Outlook {
  /**
   * Lower bound implied by dependencies and by being past due. Not a forecast:
   * null means there is not enough data to say anything.
   */
  notBefore: string | null;
  /** Days between the planned date and notBefore; 0 when on plan. */
  slipDays: number;
  overdue: boolean;
  /** Open dependencies that push this item past its planned date. */
  blockedBy: string[];
}

const DAY = 86_400_000;
export function daysBetween(from: string, to: string): number {
  return Math.round(
    (Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / DAY,
  );
}
const later = (a: string | null, b: string | null) =>
  !a ? b : !b ? a : a > b ? a : b;

/** Propagates delays through dependencies. Cancelled items are ignored. */
export function roadmapOutlook(
  items: RoadmapItem[],
  today: string,
): Map<string, Outlook> {
  const byId = new Map(items.map((i) => [i.id, i]));
  const result = new Map<string, Outlook>();
  const visiting = new Set<string>();

  function visit(item: RoadmapItem): Outlook {
    const known = result.get(item.id);
    if (known) return known;
    const open = item.status !== "completed" && item.status !== "cancelled";
    const outlook: Outlook = {
      notBefore: open ? item.planned_date : item.actual_date,
      slipDays: 0,
      overdue: false,
      blockedBy: [],
    };
    // The database forbids cycles; this only protects against bad input.
    if (visiting.has(item.id)) return outlook;
    visiting.add(item.id);
    if (open) {
      outlook.overdue = item.planned_date !== null && item.planned_date < today;
      if (outlook.overdue) outlook.notBefore = today;
      for (const id of item.dependsOn) {
        const dep = byId.get(id);
        if (!dep || dep.status === "cancelled" || dep.status === "completed")
          continue;
        const depDate = visit(dep).notBefore;
        outlook.notBefore = later(outlook.notBefore, depDate);
        if (depDate && item.planned_date && depDate > item.planned_date)
          outlook.blockedBy.push(id);
      }
      if (item.planned_date && outlook.notBefore)
        outlook.slipDays = Math.max(
          0,
          daysBetween(item.planned_date, outlook.notBefore),
        );
    }
    visiting.delete(item.id);
    result.set(item.id, outlook);
    return outlook;
  }
  items.forEach(visit);
  return result;
}

/**
 * Difference in days from the approved date. "new" means the item is not part
 * of the baseline; null means one of the two dates is unknown.
 */
export function baselineDrift(
  item: Pick<RoadmapItem, "id" | "planned_date">,
  snapshot: { id: string; planned_date: string | null }[],
): number | "new" | null {
  const approved = snapshot.find((s) => s.id === item.id);
  if (!approved) return "new";
  if (!approved.planned_date || !item.planned_date) return null;
  return daysBetween(approved.planned_date, item.planned_date);
}

export function periodKey(date: string, size: "month" | "quarter"): string {
  const [year, month] = date.split("-");
  return size === "month"
    ? `${year}-${month}`
    : `${year}-Q${Math.ceil(Number(month) / 3)}`;
}

const MONTHS = [
  "Janar",
  "Shkurt",
  "Mars",
  "Prill",
  "Maj",
  "Qershor",
  "Korrik",
  "Gusht",
  "Shtator",
  "Tetor",
  "Nëntor",
  "Dhjetor",
];
export function periodLabel(key: string): string {
  const [year, part] = key.split("-");
  if (!part!.startsWith("Q")) return `${MONTHS[Number(part) - 1]} ${year}`;
  // A quarter is written as its months: "Tetor – Dhjetor 2026".
  const first = (Number(part!.slice(1)) - 1) * 3;
  return `${MONTHS[first]} – ${MONTHS[first + 2]} ${year}`;
}

/** Month grid covering every dated item, with each date's position in percent. */
export function timelineScale(dates: string[]) {
  if (!dates.length) return null;
  const sorted = [...dates].sort();
  const [fy, fm] = sorted[0]!.split("-").map(Number);
  const [ly, lm] = sorted.at(-1)!.split("-").map(Number);
  const start = Date.UTC(fy!, fm! - 1, 1);
  const end = Date.UTC(ly!, lm!, 1);
  const position = (date: string) =>
    ((Date.parse(`${date}T00:00:00Z`) - start) / (end - start)) * 100;
  const months: { key: string; left: number }[] = [];
  for (let t = start; t < end;) {
    const d = new Date(t);
    const iso = d.toISOString().slice(0, 10);
    months.push({ key: iso.slice(0, 7), left: position(iso) });
    t = Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 1);
  }
  return { months, position };
}
