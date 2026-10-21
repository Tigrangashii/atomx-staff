import { equipmentOptions, isDateOnly } from "./equipment";
import type { HrCase, StaffRole } from "../types/hr";

export function canReportEquipmentReturn(item: HrCase, actorId: string) {
  return (
    Boolean(actorId) &&
    item.kind === "equipment" &&
    item.state === "approved" &&
    item.employee_id === actorId &&
    (!item.equipment_return ||
      item.equipment_return.state === "correction_requested")
  );
}
export function canReviewEquipmentReturn(
  item: HrCase,
  role: StaffRole,
  actorId: string,
) {
  return (
    Boolean(actorId) &&
    role === "manager" &&
    item.kind === "equipment" &&
    item.state === "approved" &&
    Boolean(item.employee_id) &&
    item.employee_id !== actorId &&
    item.equipment_return?.state === "submitted"
  );
}

export interface EquipmentReturnReport {
  actual_return_date: string;
  conditions: {
    equipment_type: string;
    condition: "good" | "problem" | "";
    problem_description: string;
  }[];
  work_report: string;
  goal_outcome: "yes" | "partly" | "no" | "";
  goal_explanation: string;
  office_delivered: boolean;
}
export interface EquipmentReturn {
  state: "submitted" | "correction_requested" | "confirmed";
  report: EquipmentReturnReport;
  submitted_at: string;
  reviewed_at: string | null;
  reviewer_name: string | null;
  review_comment: string | null;
}
export const equipmentReturnLabels = {
  pending: "Kthimi ende nuk është raportuar",
  submitted: "Kthimi pret konfirmim",
  correction_requested: "Raporti i kthimit kërkon plotësim",
  confirmed: "Kthimi i konfirmuar",
};
export const goalOutcomeLabels: Record<string, string> = {
  yes: "Po",
  partly: "Pjesërisht",
  no: "Jo",
};
export function equipmentDevices(details: Record<string, unknown>) {
  const types = Array.isArray(details.equipment_types)
    ? details.equipment_types
    : [details.equipment_type];
  return types.flatMap((value) => {
    const option = equipmentOptions.find((entry) => entry.value === value);
    if (option) return [{ value: String(value), label: option.label }];
    return value === "other"
      ? [
          {
            value: "other",
            label: `Tjetër${details.description ? ` — ${details.description}` : ""}`,
          },
        ]
      : [];
  });
}
export function equipmentToday() {
  return new Date().toLocaleDateString("en-CA", {
    timeZone: "Europe/Budapest",
  });
}
/** Friendly form feedback; the locked PostgreSQL RPC is the authority. */
export function equipmentReturnError(
  report: EquipmentReturnReport,
  details: Record<string, unknown>,
  earliest: string,
  today = equipmentToday(),
): string {
  if (
    !isDateOnly(report.actual_return_date) ||
    report.actual_return_date > today ||
    report.actual_return_date < earliest
  )
    return "Data reale e kthimit duhet të jetë nga data e kërkesës deri sot.";
  const devices = equipmentDevices(details);
  if (
    !devices.length ||
    report.conditions.length !== devices.length ||
    new Set(report.conditions.map((row) => row.equipment_type)).size !==
      devices.length ||
    report.conditions.some(
      (row) =>
        !devices.some((device) => device.value === row.equipment_type) ||
        !["good", "problem"].includes(row.condition) ||
        row.problem_description.length > 2000 ||
        (row.condition === "problem" && !row.problem_description.trim()),
    )
  )
    return "Shëno gjendjen e çdo pajisjeje dhe përshkruaj problemet, nëse ka (deri në 2000 karaktere).";
  if (!report.work_report.trim() || report.work_report.length > 4000)
    return "Përshkruaj punën e realizuar (deri në 4000 karaktere).";
  if (
    !["yes", "partly", "no"].includes(report.goal_outcome) ||
    report.goal_explanation.length > 2000 ||
    (report.goal_outcome !== "yes" && !report.goal_explanation.trim())
  )
    return "Shëno nëse qëllimi u përmbush dhe shpjego përgjigjen Pjesërisht ose Jo (deri në 2000 karaktere).";
  if (report.office_delivered !== true)
    return "Konfirmo se pajisjet e listuara i ke dorëzuar në zyrë.";
  return "";
}
export function equipmentReturnRows(
  value: EquipmentReturn | null | undefined,
  details: Record<string, unknown>,
) {
  if (!value) return [["Kthimi", equipmentReturnLabels.pending]];
  const report = value.report;
  return [
    ["Kthimi", equipmentReturnLabels[value.state]],
    ["Data reale e kthimit", report.actual_return_date],
    ...report.conditions.map((row) => [
      equipmentDevices(details).find(
        (device) => device.value === row.equipment_type,
      )?.label || row.equipment_type,
      `${row.condition === "good" ? "Në rregull" : "Me problem"}${row.problem_description ? ` — ${row.problem_description}` : ""}`,
    ]),
    ["Çfarë pune realizove me pajisjet?", report.work_report],
    [
      "A e përmbushe qëllimin e kërkesës?",
      goalOutcomeLabels[report.goal_outcome] || "—",
    ],
    ...(report.goal_explanation
      ? [["Shpjegimi", report.goal_explanation]]
      : []),
    [
      "Dorëzimi në zyrë u deklarua nga punëtori",
      report.office_delivered ? "Po" : "Jo",
    ],
    ...(value.reviewer_name
      ? [
          ["Shqyrtuar nga HR", value.reviewer_name],
          ["Data e shqyrtimit", value.reviewed_at || "—"],
        ]
      : []),
    ...(value.review_comment ? [["Komenti i HR", value.review_comment]] : []),
  ];
}
