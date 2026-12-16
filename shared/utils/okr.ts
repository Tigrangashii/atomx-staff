// Deterministic OKR rules (D-005). Progress comes only from verified key-result
// measurements; unknown stays null and is never shown as zero.

export type ObjectiveLevel =
  "company" | "department" | "product" | "individual";
export type ObjectiveStatus = "draft" | "active" | "closed" | "cancelled";
export type PeriodKind = "annual" | "quarter" | "month";
export type MetricKind = "number" | "percent" | "currency";
export type KrDirection = "increase" | "decrease" | "at_least" | "at_most";
export type MeasurementStatus = "submitted" | "verified" | "rejected";
export type ReportingCurrency = "EUR" | "CHF" | "USD";
export type Health = "on_track" | "at_risk" | "off_track" | "no_data";

export interface StrategyPeriod {
  id: string;
  kind: PeriodKind;
  label: string;
  starts_on: string;
  ends_on: string;
  parent_id: string | null;
}
export interface Objective {
  id: string;
  period_id: string;
  parent_id: string | null;
  level: ObjectiveLevel;
  department_id: string | null;
  project_id: string | null;
  owner_id: string | null;
  title: string;
  description: string | null;
  status: ObjectiveStatus;
  confidence: number | null;
  approved_by: string | null;
  approved_at: string | null;
  closed_reason: string | null;
  dependencies?: string | null;
  revision: number;
  created_at: string;
}
export interface KeyResult {
  id: string;
  objective_id: string;
  owner_id: string | null;
  title: string;
  metric_kind: MetricKind;
  unit: string | null;
  currency: ReportingCurrency | null;
  direction: KrDirection;
  baseline: number | null;
  target: number;
  due_on: string | null;
  weight: number;
  status: "active" | "cancelled";
  revision: number;
}
export interface Measurement {
  id: string;
  key_result_id: string;
  value: number;
  measured_on: string;
  evidence_note: string;
  evidence_url: string | null;
  status: MeasurementStatus;
  submitted_by: string | null;
  submitted_at: string;
  reviewed_by: string | null;
  reviewed_at: string | null;
  review_note: string | null;
  revision: number;
}

export const OBJECTIVE_LEVELS: Record<ObjectiveLevel, string> = {
  company: "Kompania",
  department: "Departamenti",
  product: "Produkti / projekti",
  individual: "Individual",
};
export const OBJECTIVE_STATUSES: Record<ObjectiveStatus, string> = {
  draft: "Draft",
  active: "Aprovuar",
  closed: "Mbyllur",
  cancelled: "Anuluar",
};
export const PERIOD_KINDS: Record<PeriodKind, string> = {
  annual: "Vjetor",
  quarter: "Tremujor",
  month: "Mujor",
};
export const METRIC_KINDS: Record<MetricKind, string> = {
  number: "Numër",
  percent: "Përqindje",
  currency: "Shumë monetare",
};
export const KR_DIRECTIONS: Record<KrDirection, string> = {
  increase: "Rrit nga baza në synim",
  decrease: "Ul nga baza në synim",
  at_least: "Mbaj të paktën synimin",
  at_most: "Mbaj jo më shumë se synimi",
};
export const MEASUREMENT_STATUSES: Record<MeasurementStatus, string> = {
  submitted: "Në pritje të verifikimit",
  verified: "Verifikuar",
  rejected: "Refuzuar",
};
export const HEALTH_LABELS: Record<Health, string> = {
  on_track: "Në rrugë të mbarë",
  at_risk: "Në rrezik",
  off_track: "Jashtë planit",
  no_data: "Pa të dhëna të verifikuara",
};

const toNumber = (value: unknown): number | null => {
  if (value === null || value === undefined || value === "") return null;
  const n = typeof value === "number" ? value : Number(value);
  return Number.isFinite(n) ? n : null;
};

/** Latest verified measurement by measurement date, then review time. */
export function latestVerified(
  measurements: Measurement[],
): Measurement | null {
  let best: Measurement | null = null;
  for (const m of measurements) {
    if (m.status !== "verified") continue;
    if (
      !best ||
      m.measured_on > best.measured_on ||
      (m.measured_on === best.measured_on &&
        (m.reviewed_at || "") > (best.reviewed_at || ""))
    )
      best = m;
  }
  return best;
}

/**
 * Key-result progress in [0, 1], or null when there is no verified value.
 * increase/decrease: (current − baseline) / (target − baseline), clamped.
 * at_least/at_most: 1 when the threshold holds, otherwise 0.
 */
export function keyResultProgress(
  kr: Pick<KeyResult, "direction" | "baseline" | "target">,
  current: number | null,
): number | null {
  const value = toNumber(current);
  const target = toNumber(kr.target);
  if (value === null || target === null) return null;
  if (kr.direction === "at_least") return value >= target ? 1 : 0;
  if (kr.direction === "at_most") return value <= target ? 1 : 0;
  const baseline = toNumber(kr.baseline);
  if (baseline === null || target === baseline) return null;
  const raw = (value - baseline) / (target - baseline);
  return Math.min(1, Math.max(0, raw));
}

export interface ObjectiveProgress {
  /** Weighted mean over measured key results; null when none is measured. */
  progress: number | null;
  measured: number;
  total: number;
}

/** Weighted mean of measured, active key results. Coverage is reported separately. */
export function objectiveProgress(
  items: {
    kr: Pick<KeyResult, "weight" | "status">;
    progress: number | null;
  }[],
): ObjectiveProgress {
  let weighted = 0;
  let weights = 0;
  let measured = 0;
  let total = 0;
  for (const { kr, progress } of items) {
    if (kr.status !== "active") continue;
    total++;
    if (progress === null) continue;
    const weight = toNumber(kr.weight) ?? 1;
    measured++;
    weighted += weight * progress;
    weights += weight;
  }
  return {
    progress: weights > 0 ? weighted / weights : null,
    measured,
    total,
  };
}

/** Share of the period elapsed on `today` (YYYY-MM-DD), inclusive, in [0, 1]. */
export function elapsedShare(
  startsOn: string,
  endsOn: string,
  today: string,
): number {
  const day = (v: string) => Date.parse(`${v}T00:00:00Z`) / 86400000;
  const start = day(startsOn);
  const end = day(endsOn);
  const now = day(today);
  if (![start, end, now].every(Number.isFinite) || end < start) return 0;
  return Math.min(1, Math.max(0, (now - start + 1) / (end - start + 1)));
}

/**
 * Health compares verified progress with the elapsed share of the period.
 * Thresholds (documented, adjustable): ≥ elapsed − 10 pp on track,
 * ≥ elapsed − 30 pp at risk, otherwise off track.
 */
export function objectiveHealth(
  progress: number | null,
  elapsed: number,
): Health {
  if (progress === null) return "no_data";
  if (progress >= elapsed - 0.1) return "on_track";
  if (progress >= elapsed - 0.3) return "at_risk";
  return "off_track";
}

export function formatMetric(
  value: number | null | undefined,
  kr: Pick<KeyResult, "metric_kind" | "unit" | "currency">,
): string {
  const n = toNumber(value);
  if (n === null) return "—";
  const text = new Intl.NumberFormat("sq-AL", {
    maximumFractionDigits: 2,
  }).format(n);
  if (kr.metric_kind === "currency")
    return `${text} ${kr.currency || ""}`.trim();
  if (kr.metric_kind === "percent") return `${text}%`;
  return kr.unit ? `${text} ${kr.unit}` : text;
}

export function formatPercent(share: number | null): string {
  return share === null ? "—" : `${Math.round(share * 100)}%`;
}

export function todayInBudapest(now = new Date()): string {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Europe/Budapest",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(now);
  const get = (t: string) => parts.find((p) => p.type === t)!.value;
  return `${get("year")}-${get("month")}-${get("day")}`;
}

const MONTHS_SQ = [
  "jan",
  "shk",
  "mar",
  "pri",
  "maj",
  "qer",
  "korr",
  "gush",
  "sht",
  "tet",
  "nën",
  "dhj",
];

/** "2026-12-10" → "10 dhj 2026", independent of the browser's locale data. */
export function formatDateSq(value: string | null | undefined): string {
  if (!value) return "—";
  const [y, m, d] = value.slice(0, 10).split("-").map(Number);
  if (!y || !m || !d) return "—";
  return `${d} ${MONTHS_SQ[m - 1]} ${y}`;
}

/** ISO timestamp → "10 dhj 2026, 08:27" in Europe/Budapest. */
export function formatDateTimeSq(value: string): string {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Europe/Budapest",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  }).formatToParts(new Date(value));
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? "";
  return `${formatDateSq(`${get("year")}-${get("month")}-${get("day")}`)}, ${get("hour")}:${get("minute")}`;
}
