// Generate base table types from the live read-only OpenAPI schema.
import { writeFile } from "node:fs/promises";
for (const file of [".env", ".env.local"]) {
  try {
    process.loadEnvFile(file);
  } catch (e) {
    if (e.code !== "ENOENT") throw e;
  }
}
const url = process.env.NUXT_PUBLIC_SUPABASE_URL;
// Explicit allowlist: AtomX Staff Production (read-only schema) and AtomXStaff Dev.
const allowedHosts = [
  "nfoutdgkalussaycfmws.supabase.co",
  "ebupoipdgroxvxnexqqj.supabase.co",
];
if (!allowedHosts.includes(new URL(url).hostname)) throw Error("Wrong project");
const key = process.env.NUXT_SUPABASE_SERVICE_ROLE_KEY;
const response = await fetch(`${url}/rest/v1/`, {
  headers: {
    apikey: key,
    Authorization: `Bearer ${key}`,
    Accept: "application/openapi+json",
  },
});
if (!response.ok) throw Error(`Schema read failed: ${response.status}`);
const schema = await response.json();
const jsonType =
  "string | number | boolean | null | { [key: string]: Json | undefined } | Json[]";
function tsType(p) {
  if (p.enum) return p.enum.map((v) => JSON.stringify(v)).join(" | ");
  if (p.type === "integer" || p.type === "number") return "number";
  if (p.type === "boolean") return "boolean";
  if (p.type === "object" || p.format === "jsonb" || p.format === "json")
    return "Json";
  if (p.type === "array") return `${tsType(p.items)}[]`;
  return "string";
}
const refs = {
  daily_reports: { employee_id: "profiles", reviewed_by: "profiles" },
  leave_requests: { employee_id: "profiles", approved_by: "profiles" },
  project_files: {
    project_id: "projects",
    folder_id: "project_folders",
    uploaded_by: "profiles",
  },
  project_folders: {
    project_id: "projects",
    parent_folder_id: "project_folders",
    created_by: "profiles",
  },
  project_assignments: {
    project_id: "projects",
    user_id: "profiles",
    assigned_by: "profiles",
  },
  attendance: { employee_id: "profiles" },
  profiles: { department_id: "departments" },
  projects: { created_by: "profiles" },
  company_documents: { uploaded_by: "profiles" },
  official_holidays: { created_by: "profiles" },
  notifications: { user_id: "profiles" },
  project_phases: { project_id: "projects", owner_id: "profiles" },
  project_phase_deliverables: { phase_id: "project_phases" },
  project_phase_finance: { phase_id: "project_phases" },
  milestones: {
    project_id: "projects",
    phase_id: "project_phases",
    owner_id: "profiles",
  },
  milestone_dependencies: {
    milestone_id: "milestones",
    depends_on_id: "milestones",
  },
  roadmap_baselines: { project_id: "projects" },
  work_items: {
    project_id: "projects",
    parent_id: "work_items",
    milestone_id: "milestones",
    category: "work_categories",
    assignee_id: "profiles",
    reviewer_id: "profiles",
  },
  work_item_dependencies: {
    work_item_id: "work_items",
    depends_on_id: "work_items",
  },
  work_item_criteria: { work_item_id: "work_items" },
  work_item_comments: { work_item_id: "work_items" },
  work_schedules: { profile_id: "profiles" },
  profile_skills: { profile_id: "profiles", skill_id: "skills" },
  allocations: { profile_id: "profiles", project_id: "projects" },
  risks: { project_id: "projects" },
  management_decisions: { project_id: "projects" },
  ai_requests: { actor_id: "profiles" },
  work_item_attachments: { work_item_id: "work_items" },
  project_contracts: { project_id: "projects" },
  work_templates: { category: "work_categories" },
  crm_customer_items: { customer_id: "crm_customers" },
  employee_costs: { profile_id: "profiles" },
  project_skill_needs: { project_id: "projects", skill_id: "skills" },
  project_change_requests: { project_id: "project_contracts" },
  crm_plans: { project_id: "projects", market_id: "crm_markets" },
  crm_campaigns: { project_id: "projects", market_id: "crm_markets" },
  crm_leads: { project_id: "projects", market_id: "crm_markets" },
  crm_customers: { market_id: "crm_markets" },
  crm_subscriptions: { customer_id: "crm_customers", plan_id: "crm_plans" },
  finance_scenarios: { project_id: "projects" },
  finance_entries: { project_id: "projects" },
  finance_allocations: {
    entry_id: "finance_entries",
    project_id: "projects",
  },
  finance_budgets: { project_id: "projects" },
  objective_project_links: {
    objective_id: "objectives",
    project_id: "projects",
  },
};
const output = [];
for (const [name, def] of Object.entries(schema.definitions || {})) {
  if (!def.properties) continue;
  const properties = Object.entries(def.properties);
  const row = properties
    .map(
      ([key, p]) =>
        `        ${key}: ${tsType(p)}${(def.required || []).includes(key) ? "" : " | null"};`,
    )
    .join("\n");
  const insert = properties
    .map(
      ([key, p]) =>
        `        ${key}${!(def.required || []).includes(key) || p.default !== undefined ? "?" : ""}: ${tsType(p)}${(def.required || []).includes(key) ? "" : " | null"};`,
    )
    .join("\n");
  const rels = Object.entries(refs[name] || {})
    .map(
      ([column, table]) =>
        `{ foreignKeyName: "${name}_${column}_fkey"; columns: ["${column}"]; isOneToOne: false; referencedRelation: "${table}"; referencedColumns: ["id"] }`,
    )
    .join(",\n        ");
  output.push(
    `      ${name}: {\n        Row: {\n${row}\n        };\n        Insert: {\n${insert}\n        };\n        Update: Partial<Database["public"]["Tables"]["${name}"]["Insert"]>;\n        Relationships: [${rels}];\n      };`,
  );
}
await writeFile(
  "app/types/database.types.ts",
  `// Generated by scripts/generate-database-types.mjs from the deployed Data API.\n// Workflow RPCs are server-only; their types are maintained in shared/types/hr.ts.\nexport type Json = ${jsonType};\nexport type Database = { public: { Tables: {\n${output.join("\n")}\n}; Views: {}; Functions: {}; Enums: {}; CompositeTypes: {} } };\n`,
);
console.log(
  `Generated ${output.length} table definitions; no data or credentials written.`,
);
