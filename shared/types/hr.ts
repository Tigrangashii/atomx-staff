export type StaffRole = "owner" | "manager" | "user";
export type CaseKind = "report" | "leave" | "equipment" | "disciplinary";
export type CaseState =
  | "legacy"
  | "submitted"
  | "under_review"
  | "returned"
  | "approved"
  | "rejected"
  | "cancelled";
export type ReviewAction =
  "start_review" | "approve" | "return" | "reject" | "escalate";
export interface HrCase {
  id: string;
  kind: CaseKind;
  source_id: string;
  employee_id: string | null;
  employee_name: string;
  employee?: { avatar_url: string | null } | null;
  state: CaseState;
  stage: "hr" | "director";
  hr_decision: ReviewAction | null;
  director_decision: ReviewAction | null;
  revision: number;
  details: Record<string, any>;
  equipment_return?: import("../utils/equipment-return").EquipmentReturn | null;
  created_at: string;
  updated_at: string;
}
export interface HrEvent {
  id: string;
  case_id: string;
  actor_name: string;
  actor_role: StaffRole | "system";
  action: string;
  comment: string | null;
  created_at: string;
  snapshot: Record<string, any>;
}
export const caseStateLabels: Record<CaseState, string> = {
  legacy: "Raport historik",
  submitted: "Në pritje të shqyrtimit",
  under_review: "Në shqyrtim",
  returned: "Kthyer për përmirësim",
  approved: "Aprovuar",
  rejected: "Refuzuar",
  cancelled: "Anuluar",
};
export const actionLabels: Record<string, string> = {
  disciplinary_issued: "Masë e caktuar nga HR",
  equipment_return_submitted: "Raporti i kthimit u dorëzua",
  equipment_return_correction: "Raporti i kthimit kërkon plotësim",
  equipment_return_confirmed: "Pranimi i pajisjeve u konfirmua",
  account_deleted: "Llogaria e punëtorit u fshi",
  file_added: "Dokument i bashkëngjitur",
  imported: "Regjistrim historik",
  submitted: "Dorëzuar",
  resubmitted: "Ridërguar",
  start_review: "Filloi shqyrtimi",
  approve: "Aprovuar",
  return: "Kthyer për përmirësim",
  reject: "Refuzuar",
  escalate: "Dërguar te Drejtori",
};
export function caseColor(state: CaseState) {
  return state === "approved"
    ? "success"
    : state === "rejected"
      ? "error"
      : state === "returned"
        ? "warning"
        : state === "legacy" || state === "cancelled"
          ? "neutral"
          : "info";
}
export function allowedReviewActions(
  item: HrCase,
  role: StaffRole,
  actorId: string,
): ReviewAction[] {
  if (item.kind === "disciplinary") return [];
  if (!item.employee_id) return [];
  if (["approved", "rejected", "cancelled", "returned"].includes(item.state))
    return [];
  if (item.employee_id === actorId)
    return item.kind === "leave" && role === "manager" && item.stage === "hr"
      ? ["escalate"]
      : [];
  if (item.kind === "leave" && item.stage === "hr" && role !== "manager")
    return [];
  if (item.kind === "equipment" && role !== "manager") return [];
  if (item.stage === "director" && role !== "owner") return [];
  if (!["owner", "manager"].includes(role)) return [];
  if (item.state === "legacy") return ["start_review"];
  const actions: ReviewAction[] = ["approve", "return", "reject"];
  if (item.kind === "equipment") return ["approve", "reject"];
  if (
    item.stage === "hr" &&
    role === "manager" &&
    ["report", "leave"].includes(item.kind)
  )
    actions.push("escalate");
  return actions;
}
