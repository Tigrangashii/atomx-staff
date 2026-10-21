<script setup lang="ts">
import { readAllRows } from "~~/shared/utils/read-all-rows";
import { caseStateLabels, type HrCase } from "~~/shared/types/hr";
import { formatReportSubmission } from "~~/shared/utils/report-submission";
type Role = "owner" | "manager" | "user";
type ProjectStatus = "completed" | "in_progress" | "waiting" | "blocked";
type Employee = { id: string; full_name: string; role: Role };
type Project = { id: string; name: string };
type DailyReport = {
  id: string;
  employee_id: string;
  report_date: string;
  created_at: string;
  project_name: string;
  content: string;
  completed_tasks: string;
  problems: string | null;
  hours_worked: number | null;
  project_status: ProjectStatus;
  tomorrow_plan: string;
  employee?: {
    full_name: string;
    email?: string;
    avatar_url: string | null;
  } | null;
};

definePageMeta({ middleware: ["auth", "permissions"] });

const supabase = useSupabaseClient();
const workflow = useHrWorkflow();
const reviewStates = ref<HrCase[]>([]);
const reviewFilter = ref("all");
const { print, canPrint } = useHrPrint();
const reviewMap = computed(
  () => new Map(reviewStates.value.map((c) => [c.source_id, c])),
);
const visibleReports = computed(() =>
  reports.value.filter(
    (r) =>
      reviewFilter.value === "all" ||
      reviewMap.value.get(r.id)?.state === reviewFilter.value,
  ),
);
const reviewFilterItems = [
  { label: "Të gjitha vendimet", value: "all" },
  ...Object.entries(caseStateLabels).map(([value, label]) => ({
    value,
    label,
  })),
];
function reportDecisionFields(sourceId: string): string[][] {
  const state = reviewMap.value.get(sourceId)?.state;
  return state && state !== "legacy"
    ? [["Vendimi", caseStateLabels[state]]]
    : [];
}
function printReports() {
  if (!selectedReports.value.length) return;
  print(
    "Raportet e stafit",
    selectedReports.value.map((r) => ({
      title: `${r.employee?.full_name || "—"} · ${r.report_date}`,
      layout: "stacked",
      metadata: [
        ["Projekti", r.project_name],
        ["Dorëzuar më", formatReportSubmission(r.created_at)],
        ["Orët", r.hours_worked],
        ["Statusi i projektit", statusLabel(r.project_status)],
        ...reportDecisionFields(r.id),
      ],
      rows: [
        ["Çka punoi sot", r.content],
        ["Detyrat", r.completed_tasks],
        ["Problemet", r.problems],
        ["Plani për nesër", r.tomorrow_plan],
      ],
    })),
  );
}
const today = new Date().toISOString().slice(0, 10);
const filters = reactive({
  startDate: today,
  endDate: today,
  employeeId: "all",
  project: "all",
  status: "all" as ProjectStatus | "all",
});
const reports = ref<DailyReport[]>([]);
const { page, pageRows } = useHrPagination(visibleReports);
const {
  selectedIds,
  selectedRows: selectedReports,
  allSelected,
  partiallySelected,
  toggle,
  toggleAll,
  clearSelection,
} = useHrSelection(visibleReports, pageRows);
const employees = ref<Employee[]>([]);
const projects = ref<Project[]>([]);
const loading = ref(true);
const filtering = ref(false);
const errorMessage = ref("");
const exportingPdf = ref(false);
const selectedReport = ref<DailyReport | null>(null);
const detailModalOpen = ref(false);
const summaryOpen = ref(true);
const statuses = [
  { label: "Completed", value: "completed" },
  { label: "In Progress", value: "in_progress" },
  { label: "Waiting", value: "waiting" },
  { label: "Blocked", value: "blocked" },
];

const employeeItems = computed(() => [
  { label: "Të gjithë përdoruesit", value: "all" },
  ...employees.value.map((employee) => ({
    label: employee.full_name,
    value: employee.id,
  })),
]);
const projectItems = computed(() => [
  { label: "Të gjitha projektet", value: "all" },
  ...projects.value.map((project) => ({
    label: project.name,
    value: project.name,
  })),
]);
const statusItems = computed(() => [
  { label: "Të gjitha statuset", value: "all" },
  ...statuses,
]);

function statusLabel(status: ProjectStatus) {
  return statuses.find((item) => item.value === status)?.label || status;
}

function statusColor(status: ProjectStatus) {
  if (status === "completed") return "success";
  if (status === "blocked") return "error";
  if (status === "waiting") return "warning";
  return "info";
}

async function loadEmployees() {
  return readAllRows<Employee>((from, to) =>
    supabase
      .from("profiles")
      .select("id, full_name, role")
      .order("full_name")
      .order("id")
      .range(from, to),
  );
}

let loadVersion = 0;
let filterTimer: ReturnType<typeof setTimeout> | undefined;
async function loadReports() {
  clearTimeout(filterTimer);
  const version = ++loadVersion;
  const requestedFilters = { ...filters };
  filtering.value = true;
  errorMessage.value = "";
  try {
    const [rows, states] = await Promise.all([
      (async () => {
        let query = supabase
          .from("daily_reports")
          .select(
            "id, employee_id, report_date, created_at, project_name, content, completed_tasks, problems, hours_worked, project_status, tomorrow_plan, employee:profiles!daily_reports_employee_id_fkey(full_name, email, avatar_url)",
          )
          .gte("report_date", requestedFilters.startDate)
          .lte("report_date", requestedFilters.endDate)
          .order("report_date", { ascending: false })
          .order("created_at", { ascending: false })
          .order("id");

        if (requestedFilters.employeeId !== "all")
          query = query.eq("employee_id", requestedFilters.employeeId);
        if (requestedFilters.project !== "all")
          query = query.eq("project_name", requestedFilters.project);
        if (requestedFilters.status !== "all")
          query = query.eq("project_status", requestedFilters.status);
        const rows: DailyReport[] = [];
        let count: number;
        do {
          const { data, error } = await query.range(
            rows.length,
            rows.length + 499,
          );
          if (error) throw error;
          count = data?.length || 0;
          rows.push(...((data || []) as DailyReport[]));
        } while (count === 500);
        return rows;
      })(),
      workflow.cases("report"),
    ]);
    if (version !== loadVersion) return;
    reports.value = rows;
    reviewStates.value = states;
  } catch (error: any) {
    if (version === loadVersion)
      errorMessage.value = error?.message || "Raportet nuk u ngarkuan.";
  } finally {
    if (version === loadVersion) filtering.value = false;
  }
}

async function load() {
  loading.value = true;
  try {
    const [, employeeRows, projectResult] = await Promise.all([
      workflow.init(),
      loadEmployees(),
      supabase
        .from("projects")
        .select("id, name")
        .eq("is_active", true)
        .order("name"),
      loadReports(),
    ]);
    const { data: projectData, error: projectError } = projectResult;
    if (projectError && projectError.code !== "42P01") throw projectError;
    employees.value = employeeRows;
    projects.value = (projectData || []) as Project[];
  } catch (error: any) {
    errorMessage.value = error?.message || "Të dhënat nuk u ngarkuan.";
  } finally {
    loading.value = false;
  }
}

const totalHours = computed(() =>
  reports.value.reduce(
    (sum, report) => sum + Number(report.hours_worked || 0),
    0,
  ),
);
const activeEmployeeCount = computed(
  () => new Set(reports.value.map((report) => report.employee_id)).size,
);
const summaryByEmployee = computed(() => {
  const grouped = new Map<
    string,
    {
      name: string;
      reports: number;
      hours: number;
      problems: number;
      approved: number;
      returned: number;
      rejected: number;
    }
  >();
  for (const report of visibleReports.value) {
    const key = report.employee_id;
    const existing = grouped.get(key) || {
      name: report.employee?.full_name || "—",
      reports: 0,
      hours: 0,
      problems: 0,
      approved: 0,
      returned: 0,
      rejected: 0,
    };
    existing.reports++;
    const decision = reviewMap.value.get(report.id)?.state;
    if (decision === "approved") existing.approved++;
    if (decision === "returned") existing.returned++;
    if (decision === "rejected") existing.rejected++;
    existing.hours += Number(report.hours_worked || 0);
    if (report.problems?.trim()) existing.problems++;
    grouped.set(key, existing);
  }
  return [...grouped.values()].sort((a, b) => b.hours - a.hours);
});
const { page: summaryPage, pageRows: pagedSummary } =
  useHrPagination(summaryByEmployee);

function clearFilters() {
  filters.startDate = today;
  filters.endDate = today;
  filters.employeeId = "all";
  filters.project = "all";
  filters.status = "all";
  reviewFilter.value = "all";
}

async function exportExcel() {
  const XLSX = await import("xlsx");
  const rows = visibleReports.value.map((report) => ({
    Punëtori: report.employee?.full_name || "—",
    Data: report.report_date,
    "Dorëzuar më": formatReportSubmission(report.created_at),
    Email: report.employee?.email || "—",
    Projekti: report.project_name,
    "Çka punoi sot": report.content || "—",
    "Orë pune": report.hours_worked ?? 0,
    Statusi: statusLabel(report.project_status),
    Vendimi: caseStateLabels[reviewMap.value.get(report.id)?.state || "legacy"],
    "Detyrat e përfunduara": report.completed_tasks,
    Problemet: report.problems || "—",
    "Plani për nesër": report.tomorrow_plan,
  }));
  const workbook = XLSX.utils.book_new();
  const sheet = XLSX.utils.json_to_sheet(rows);
  XLSX.utils.book_append_sheet(workbook, sheet, "Raportet");
  XLSX.writeFile(
    workbook,
    `raportet-${filters.startDate}-${filters.endDate}.xlsx`,
  );
}

async function exportPdfSummary() {
  const [{ default: jsPDF }, autoTableModule] = await Promise.all([
    import("jspdf"),
    import("jspdf-autotable"),
  ]);
  const autoTable = autoTableModule.default;
  const doc = new jsPDF({ orientation: "landscape" });
  doc.setFontSize(16);
  doc.text("Raportet e stafit", 14, 15);
  doc.setFontSize(9);
  doc.text(`${filters.startDate} — ${filters.endDate}`, 14, 22);
  autoTable(doc, {
    startY: 28,
    head: [["Punëtori", "Data", "Projekti", "Orë", "Statusi", "Probleme"]],
    body: reports.value.map((report) => [
      report.employee?.full_name || "—",
      report.report_date,
      report.project_name,
      String(report.hours_worked ?? 0),
      statusLabel(report.project_status),
      report.problems || "—",
    ]),
  });
  doc.save(`raportet-${filters.startDate}-${filters.endDate}.pdf`);
}

async function exportPdf() {
  if (!canPrint.value || !visibleReports.value.length || exportingPdf.value)
    return;
  exportingPdf.value = true;
  errorMessage.value = "";
  try {
    const { createHrPdf, loadHrPdfLogo } =
      await import("~~/shared/utils/hr-pdf");
    const doc = await createHrPdf(
      "Raporti ditor",
      visibleReports.value.map((report) => ({
        title: `${report.employee?.full_name || "—"} | ${report.report_date}`,
        layout: "stacked",
        metadata: [
          ["Email", report.employee?.email || "—"],
          ["Dorëzuar më", formatReportSubmission(report.created_at)],
          ["Projekti", report.project_name],
          ["Orë pune", String(report.hours_worked ?? 0)],
          ["Statusi i projektit", statusLabel(report.project_status)],
          ...reportDecisionFields(report.id),
        ],
        rows: [
          ["Çka punoi sot?", report.content || "—"],
          ["Detyrat e përfunduara", report.completed_tasks || "—"],
          ["Problemet", report.problems || "Nuk ka shënuar problem."],
          ["Plani për nesër", report.tomorrow_plan || "—"],
        ],
      })),
      await loadHrPdfLogo(),
    );
    doc.save(`raportet-${filters.startDate}-${filters.endDate}.pdf`);
  } catch (error: any) {
    errorMessage.value =
      error?.message || "PDF-ja nuk u përgatit. Provo përsëri.";
  } finally {
    exportingPdf.value = false;
  }
}

onBeforeUnmount(() => {
  ++loadVersion;
  clearTimeout(filterTimer);
});
watch(
  () => [
    filters.startDate,
    filters.endDate,
    filters.employeeId,
    filters.project,
    filters.status,
  ],
  () => {
    clearTimeout(filterTimer);
    // Coalesce a range/filter reset into a single request.
    ++loadVersion;
    filterTimer = setTimeout(() => {
      void loadReports();
    }, 150);
  },
);

function openReport(report: DailyReport) {
  selectedReport.value = report;
  detailModalOpen.value = true;
}

onMounted(load);
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Raportet e stafit"
      description="Shqyrto punën e ekipit, ndiq përmirësimet dhe ruaj çdo vendim."
      icon="i-lucide-clipboard-check"
    >
      <UButton
        label="Eksporto Excel"
        icon="i-lucide-file-spreadsheet"
        color="neutral"
        variant="outline"
        :disabled="!reports.length"
        @click="exportExcel"
      />
      <UButton
        label="Eksporto PDF"
        :loading="exportingPdf"
        icon="i-lucide-file-down"
        color="neutral"
        variant="outline"
        :disabled="!reports.length"
        @click="exportPdf"
      />
    </HrPageHeader>
    <HrOverview
      :loading="loading"
      :items="[
        {
          label: 'Raporte në periudhë',
          value: reports.length,
          icon: 'i-lucide-files',
        },
        {
          label: 'Orë të raportuara',
          value: totalHours,
          icon: 'i-lucide-clock-3',
        },
        {
          label: 'Punëtorë',
          value: activeEmployeeCount,
          icon: 'i-lucide-users',
          tone: 'success',
        },
        {
          label: 'Në pritje të shqyrtimit',
          value: reports.filter((r) =>
            ['submitted', 'under_review'].includes(
              reviewMap.get(r.id)?.state || '',
            ),
          ).length,
          icon: 'i-lucide-hourglass',
          tone: 'warning',
        },
      ]"
    />

    <UAlert
      v-if="errorMessage"
      color="error"
      variant="subtle"
      title="Gabim"
      :description="errorMessage"
    />

    <UCard class="hr-filter-panel">
      <template #header
        ><h3 class="flex items-center gap-2 text-xs font-semibold text-muted">
          <UIcon name="i-lucide-sliders-horizontal" class="size-4" />
          Filtro raportet
        </h3></template
      >
      <div class="grid grid-cols-2 gap-3 xl:grid-cols-6 xl:items-end">
        <UFormField label="Nga data"
          ><UInput v-model="filters.startDate" type="date" class="w-full"
        /></UFormField>
        <UFormField label="Deri më datë"
          ><UInput v-model="filters.endDate" type="date" class="w-full"
        /></UFormField>
        <UFormField label="Përdoruesi"
          ><USelect
            v-model="filters.employeeId"
            :items="employeeItems"
            class="w-full"
        /></UFormField>
        <UFormField label="Projekti"
          ><USelect
            v-model="filters.project"
            :items="projectItems"
            class="w-full"
        /></UFormField>
        <UFormField label="Vendimi i shqyrtimit"
          ><USelect
            v-model="reviewFilter"
            :items="reviewFilterItems"
            aria-label="Filtro sipas vendimit"
            class="w-full"
        /></UFormField>
        <div class="flex gap-2">
          <UButton
            size="md"
            label="Pastro"
            color="neutral"
            variant="soft"
            class="flex-1 justify-center"
            @click="clearFilters"
          /><UButton
            size="md"
            label="Filtro"
            icon="i-lucide-filter"
            class="flex-1 justify-center"
            :loading="filtering"
            @click="loadReports"
          />
        </div>
      </div>
    </UCard>

    <UCard class="hr-card">
      <template #header>
        <div class="flex items-center justify-between gap-3">
          <div>
            <h3 class="font-semibold text-highlighted">Raportet e dorëzuara</h3>
            <p class="mt-1 text-sm text-muted">
              {{ visibleReports.length }} raport(e) u gjetën.
            </p>
          </div>
          <span
            class="rounded-full border border-default px-3 py-1 text-xs text-muted"
            >{{ visibleReports.length }} raporte</span
          >
        </div>
      </template>
      <USkeleton v-if="loading" class="h-40 w-full" />
      <div v-else class="hr-table-wrap">
        <table class="hr-data-table w-full min-w-[950px] text-left text-sm">
          <thead class="border-b border-default text-xs uppercase text-muted">
            <tr>
              <th v-if="canPrint" class="w-10 px-3 py-3">
                <UCheckbox
                  :model-value="
                    partiallySelected ? 'indeterminate' : allSelected
                  "
                  aria-label="Zgjidh të gjitha raportet e dukshme"
                  @update:model-value="toggleAll($event === true)"
                />
              </th>
              <th class="px-4 py-3">Përdoruesi</th>
              <th class="px-4 py-3">Data e raportit</th>
              <th
                class="px-4 py-3"
                title="Zona kohore e kompanisë: Europe/Budapest"
              >
                Dorëzuar më
              </th>
              <th class="px-4 py-3">Projekti</th>
              <th class="px-4 py-3">Orët</th>
              <th class="px-4 py-3">Statusi i projektit</th>
              <th class="px-4 py-3">Vendimi</th>
              <th class="px-4 py-3">Veprimi</th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="report in pageRows"
              :key="report.id"
              class="border-b border-default transition-colors hover:bg-elevated/50 last:border-0"
              :class="{ 'bg-primary/5': selectedIds.includes(report.id) }"
            >
              <td v-if="canPrint" class="px-3 py-4">
                <UCheckbox
                  :model-value="selectedIds.includes(report.id)"
                  :aria-label="`Zgjidh raportin ${report.employee?.full_name || ''} ${report.report_date}`"
                  @update:model-value="toggle(report.id, $event === true)"
                />
              </td>
              <td class="px-4 py-4 font-medium text-highlighted">
                <HrPerson
                  :name="report.employee?.full_name || '—'"
                  :employee-id="report.employee_id"
                  :photo="report.employee?.avatar_url"
                />
              </td>
              <td class="whitespace-nowrap px-4 py-4 tabular-nums text-muted">
                {{ report.report_date }}
              </td>
              <td class="whitespace-nowrap px-4 py-4 tabular-nums text-muted">
                <time :datetime="report.created_at" title="Europe/Budapest">{{
                  formatReportSubmission(report.created_at)
                }}</time>
              </td>
              <td class="px-4 py-4 text-muted">{{ report.project_name }}</td>
              <td class="px-4 py-4 font-medium tabular-nums text-highlighted">
                {{ report.hours_worked ?? "—" }}
                <span class="text-xs font-normal text-muted">h</span>
              </td>
              <td class="px-4 py-4">
                <UBadge
                  :color="statusColor(report.project_status)"
                  variant="subtle"
                  >{{ statusLabel(report.project_status) }}</UBadge
                >
              </td>
              <td class="px-4 py-4">
                <HrStateBadge
                  :state="reviewMap.get(report.id)?.state || 'legacy'"
                />
                <span
                  v-if="reviewMap.get(report.id)?.stage === 'director'"
                  class="block text-xs text-muted"
                  >Te Drejtori</span
                >
              </td>
              <td class="px-4 py-4">
                <UButton
                  label="Shiko"
                  icon="i-lucide-eye"
                  size="sm"
                  variant="soft"
                  @click="openReport(report)"
                />
              </td>
            </tr>
            <tr v-if="!visibleReports.length">
              <td
                :colspan="8 + (canPrint ? 1 : 0)"
                class="text-center text-muted"
              >
                <HrEmptyState title="Nuk ka raporte për këtë periudhë" />
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <template #footer
        ><HrTableFooter
          v-model:page="page"
          :count="selectedReports.length"
          :total="visibleReports.length"
          @clear="clearSelection"
          @print="printReports"
      /></template>
    </UCard>

    <UCard class="hr-card">
      <template #header
        ><button
          class="flex w-full items-center justify-between text-left"
          @click="summaryOpen = !summaryOpen"
        >
          <span
            ><span class="block font-semibold text-highlighted"
              >Përmbledhje sipas punëtorit</span
            ><span class="mt-1 block text-sm text-muted"
              >Orët, raportet dhe problemet në periudhën e zgjedhur.</span
            ></span
          ><UIcon
            :name="
              summaryOpen ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'
            "
            class="size-5 text-muted"
          /></button
      ></template>
      <div v-if="summaryOpen" class="overflow-x-auto">
        <table
          class="w-full min-w-[560px] text-left text-sm"
          aria-label="Përmbledhja e raporteve sipas punëtorit"
        >
          <thead class="border-b border-default text-xs uppercase text-muted">
            <tr>
              <th class="px-4 py-3">Punëtori</th>
              <th class="px-4 py-3">Raporte</th>
              <th class="px-4 py-3">Orë totale</th>
              <th class="px-4 py-3">Aprovuara</th>
              <th class="px-4 py-3">Për përmirësim</th>
              <th class="px-4 py-3">Refuzuara</th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="item in pagedSummary"
              :key="item.name"
              class="border-b border-default last:border-0"
            >
              <td class="px-4 py-3 font-medium text-highlighted">
                {{ item.name }}
              </td>
              <td class="px-4 py-3 text-muted">{{ item.reports }}</td>
              <td class="px-4 py-3 text-muted">{{ item.hours.toFixed(2) }}</td>
              <td class="px-4 py-3">
                {{ item.approved }}
              </td>
              <td class="px-4 py-3">
                {{ item.returned }}
              </td>
              <td class="px-4 py-3">
                {{ item.rejected }}
              </td>
            </tr>
            <tr v-if="!summaryByEmployee.length">
              <td :colspan="6" class="px-4 py-8 text-center text-muted">
                Nuk ka të dhëna për përmbledhje.
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <template v-if="summaryOpen" #footer>
        <HrTableFooter
          v-model:page="summaryPage"
          :total="summaryByEmployee.length"
          :printing="false"
          test-id="report-summary-footer"
        />
      </template>
    </UCard>

    <USlideover
      v-model:open="detailModalOpen"
      title="Shqyrtimi i raportit ditor"
      description="Përmbajtja e raportit, vendimi dhe historiku."
      :ui="{
        content: 'w-full sm:max-w-2xl',
        body: 'bg-elevated/30 p-0 sm:p-0 overflow-hidden flex min-h-0 flex-col',
      }"
    >
      <template #body>
        <HrCaseReview
          v-if="selectedReport && reviewMap.get(selectedReport.id)"
          :case-id="reviewMap.get(selectedReport.id)!.id"
          @close="detailModalOpen = false"
          @changed="loadReports"
        />
        <div
          v-else-if="selectedReport"
          class="space-y-5 overflow-y-auto p-4 sm:p-6"
        >
          <UAlert
            color="warning"
            variant="subtle"
            title="Raporti nuk është lidhur me shqyrtimin"
            description="Ky panel është vetëm për lexim. Kontakto administratorin për verifikimin e lidhjes së raportit me regjistrin e shqyrtimit."
          />
          <div class="grid gap-4 sm:grid-cols-3">
            <div>
              <p class="text-xs uppercase text-muted">Përdoruesi</p>
              <p class="font-medium text-highlighted">
                {{ selectedReport.employee?.full_name || "—" }}
              </p>
            </div>
            <div>
              <p class="text-xs uppercase text-muted">Data</p>
              <p class="font-medium text-highlighted">
                {{ selectedReport.report_date }}
              </p>
            </div>
            <div>
              <p class="text-xs uppercase text-muted">Dorëzuar më</p>
              <p class="font-medium text-highlighted">
                {{ formatReportSubmission(selectedReport.created_at) }}
              </p>
            </div>
            <div>
              <p class="text-xs uppercase text-muted">Projekti</p>
              <p class="font-medium text-highlighted">
                {{ selectedReport.project_name }}
              </p>
            </div>
          </div>
          <div class="grid gap-4 sm:grid-cols-2">
            <div>
              <p class="text-sm font-medium text-highlighted">Çka punoi sot?</p>
              <p class="mt-1 whitespace-pre-wrap text-sm text-muted">
                {{ selectedReport.content || "—" }}
              </p>
            </div>
            <div>
              <p class="text-sm font-medium text-highlighted">
                Detyrat e përfunduara
              </p>
              <p class="mt-1 whitespace-pre-wrap text-sm text-muted">
                {{ selectedReport.completed_tasks || "—" }}
              </p>
            </div>
            <div>
              <p class="text-sm font-medium text-highlighted">Problemet</p>
              <p class="mt-1 whitespace-pre-wrap text-sm text-muted">
                {{ selectedReport.problems || "Nuk ka shënuar problem." }}
              </p>
            </div>
            <div>
              <p class="text-sm font-medium text-highlighted">
                Plani për nesër
              </p>
              <p class="mt-1 whitespace-pre-wrap text-sm text-muted">
                {{ selectedReport.tomorrow_plan || "—" }}
              </p>
            </div>
          </div>
          <div class="flex flex-wrap gap-3 border-t border-default pt-4">
            <UBadge color="neutral" variant="subtle"
              >Orë: {{ selectedReport.hours_worked ?? "—" }}</UBadge
            ><UBadge
              :color="statusColor(selectedReport.project_status)"
              variant="subtle"
              >{{ statusLabel(selectedReport.project_status) }}</UBadge
            >
          </div>
        </div>
      </template>
    </USlideover>
  </section>
</template>
