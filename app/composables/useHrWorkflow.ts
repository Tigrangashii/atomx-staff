import type { CaseKind, HrCase, StaffRole } from "~~/shared/types/hr";
export function useHrWorkflow() {
  const config = useState("hr-workflow-config", () => ({
    role: "user" as StaffRole,
    actorId: "",
  }));
  async function init() {
    config.value = await $fetch("/api/hr/config");
  }
  async function cases(kind: CaseKind, mine = false) {
    const rows: HrCase[] = [];
    let page: HrCase[];
    do {
      page = await $fetch<HrCase[]>("/api/hr/cases", {
        query: { kind, mine, offset: rows.length },
      });
      rows.push(...page);
    } while (page.length === 500);
    return rows;
  }
  async function hasCases(kind: CaseKind, mine = false) {
    const rows = await $fetch<HrCase[]>("/api/hr/cases", {
      query: { kind, mine, limit: 1 },
    });
    return rows.length > 0;
  }
  return { config, init, cases, hasCases };
}
