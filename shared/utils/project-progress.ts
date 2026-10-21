export interface MonthlyProgressRevision {
  percentage: number;
  reported_by: string;
  reported_name: string;
  reported_at: string;
  revision: number;
}
export interface MonthlyProgressEntry extends MonthlyProgressRevision {
  history: MonthlyProgressRevision[];
}
export type MonthlyProgress = Record<string, MonthlyProgressEntry>;
export interface ProjectProgressResponse {
  project: { id: string; name: string; is_active: boolean };
  canWrite: boolean;
  monthlyProgress: MonthlyProgress;
}
export function isProgressMonth(value: unknown): value is string {
  return (
    typeof value === "string" &&
    /^(?!0000)[0-9]{4}-(0[1-9]|1[0-2])$/.test(value)
  );
}
export function isProgressPercentage(value: unknown): value is number {
  return (
    typeof value === "number" &&
    Number.isFinite(value) &&
    value >= 0 &&
    value <= 100 &&
    Number(value.toFixed(2)) === value
  );
}
export function currentProgressMonth() {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Europe/Budapest",
    year: "numeric",
    month: "2-digit",
  }).formatToParts(new Date());
  return `${parts.find((part) => part.type === "year")!.value}-${parts.find((part) => part.type === "month")!.value}`;
}
const months = [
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
export function progressMonthLabel(month: string) {
  return isProgressMonth(month)
    ? `${months[Number(month.slice(5)) - 1]} ${month.slice(0, 4)}`
    : month;
}

export function projectProgressSeries(progress: MonthlyProgress, year: string) {
  return months.map((label, index) => {
    const month = `${year}-${String(index + 1).padStart(2, "0")}`;
    const entry = progress[month];
    return { month, label, percentage: entry?.percentage ?? null };
  });
}
