<script setup lang="ts">
import { caseStateLabels, type HrCase } from "~~/shared/types/hr";
import {
  annualLeaveBalance,
  type DisciplinaryDeductionTotal,
} from "~~/shared/utils/disciplinary-leave";
type LeaveRequest = {
  id: string;
  employee_id: string;
  email: string | null;
  phone: string | null;
  leave_type: "annual" | "sick" | "unpaid" | "other";
  start_date: string;
  end_date: string;
  reason: string | null;
  rejection_reason: string | null;
  medical_certificate_path: string | null;
  status: "pending" | "approved" | "rejected" | "cancelled";
  employee?: { full_name: string; avatar_url: string | null } | null;
};
type LeaveProfile = {
  id: string;
  full_name: string;
  contract_date: string | null;
  annual_leave_days: number;
  role: "owner" | "manager" | "user";
};
type OfficialHoliday = { holiday_date: string };

definePageMeta({ middleware: ["auth"] });

const supabase = useSupabaseClient();
const workflow = useHrWorkflow();
const caseRows = ref<HrCase[]>([]);
const hasOwnDisciplinaryCase = ref(false);
const caseMap = computed(
  () => new Map(caseRows.value.map((c) => [c.source_id, c])),
);
const caseModalOpen = ref(false);
const selectedCaseId = ref("");
const { print, canPrint } = useHrPrint();
function printLeaves() {
  if (!selectedLeaves.value.length) return;
  print(
    "Kërkesë për pushim",
    selectedLeaves.value.map((r) => ({
      title: `${r.employee?.full_name || "Punëtori"} · ${r.start_date}`,
      rows: [
        ["Punëtori", r.employee?.full_name || "—"],
        ["Lloji", leaveTypeLabel(r.leave_type)],
        ["Nga", r.start_date],
        ["Data e kthimit në punë", r.end_date],
        ["Ditët e punës", leaveDays(r)],
        ["Arsyeja", r.reason],
        [
          "Statusi",
          caseMap.value.has(r.id)
            ? caseStateLabels[caseMap.value.get(r.id)!.state]
            : statusLabel(r.status),
        ],
        ["Arsyeja e refuzimit", r.rejection_reason],
        [
          "Shqyrtimi",
          caseMap.value.get(r.id)?.stage === "director" ? "Drejtori" : "HR",
        ],
      ],
    })),
  );
}
const requests = ref<LeaveRequest[]>([]);
const loading = ref(true);
const saving = ref(false);
const modalOpen = ref(false);
const balancesModalOpen = ref(false);
const role = ref<"owner" | "manager" | "user">("user");
const errorMessage = ref("");
const successMessage = ref("");
const leaveProfiles = ref<LeaveProfile[]>([]);
const deductionTotals = ref<DisciplinaryDeductionTotal[] | null>(null);
const balanceError = ref("");
const balancesLoading = ref(false);
const balanceSourceError = ref("");
let ownProfile: LeaveProfile | null = null;
let loadVersion = 0;
let balanceVersion = 0;
let activeLoad: Promise<void> | undefined;
let balancePending: Promise<void> | undefined;
const searchQuery = ref("");
const stateFilter = ref("all");
const stateOptions = [
  { label: "Të gjitha statuset", value: "all" },
  ...Object.entries(caseStateLabels).map(([value, label]) => ({
    value,
    label,
  })),
];
const medicalCertificate = ref<File | null>(null);
const certificateLoadingId = ref<string | null>(null);
const officialHolidayDates = ref<Set<string>>(new Set());

const form = reactive({
  leaveType: "annual" as LeaveRequest["leave_type"],
  startDate: new Date().toISOString().slice(0, 10),
  endDate: new Date().toISOString().slice(0, 10),
  email: "",
  phone: "",
  reason: "",
});

const leaveTypes = [
  { label: "Pushim vjetor", value: "annual" },
  { label: "Pushim mjekësor", value: "sick" },
  { label: "Pa pagesë", value: "unpaid" },
  { label: "Tjetër", value: "other" },
];

const canReview = computed(
  () => role.value === "owner" || role.value === "manager",
);
const filteredRequests = computed(() => {
  const query = canReview.value
    ? searchQuery.value.trim().toLocaleLowerCase("sq-AL")
    : "";
  return requests.value.filter(
    (request) =>
      (!canReview.value ||
        stateFilter.value === "all" ||
        (caseMap.value.get(request.id)?.state ||
          (request.status === "pending" ? "submitted" : request.status)) ===
          stateFilter.value) &&
      `${request.employee?.full_name || ""} ${request.reason || ""}`
        .toLocaleLowerCase("sq-AL")
        .includes(query),
  );
});
const overview = computed(() => {
  const state = (request: LeaveRequest) =>
    caseMap.value.get(request.id)?.state ||
    (request.status === "pending" ? "submitted" : request.status);
  return [
    {
      label: "Kërkesa gjithsej",
      value: requests.value.length,
      icon: "i-lucide-calendar-days",
    },
    {
      label: "Në pritje të vendimit",
      value: requests.value.filter((r) =>
        ["submitted", "under_review"].includes(state(r)),
      ).length,
      icon: "i-lucide-clock-3",
      tone: "warning" as const,
    },
    {
      label: "Të aprovuara",
      value: requests.value.filter((r) => state(r) === "approved").length,
      icon: "i-lucide-circle-check",
      tone: "success" as const,
    },
    {
      label: "Për përmirësim",
      value: requests.value.filter((r) => state(r) === "returned").length,
      icon: "i-lucide-rotate-cw",
      tone: "neutral" as const,
    },
  ];
});
const { page, pageRows } = useHrPagination(filteredRequests);
const {
  selectedIds,
  selectedRows: selectedLeaves,
  allSelected,
  partiallySelected,
  toggle,
  toggleAll,
  clearSelection,
} = useHrSelection(filteredRequests, pageRows);

// Reuse counts across rendering, printing and balances; holidays invalidate the cache.
const leaveDayCache = computed(() => ({
  holidays: officialHolidayDates.value,
  values: new Map<string, number>(),
}));
function leaveDays(request: LeaveRequest) {
  const cache = leaveDayCache.value;
  const key = `${request.start_date}/${request.end_date}`;
  const cached = cache.values.get(key);
  if (cached !== undefined) return cached;
  const [startYear = 1970, startMonth = 1, startDay = 1] = request.start_date
    .split("-")
    .map(Number);
  const [endYear = 1970, endMonth = 1, endDay = 1] = request.end_date
    .split("-")
    .map(Number);
  const current = new Date(startYear, startMonth - 1, startDay);
  const end = new Date(endYear, endMonth - 1, endDay);
  let days = 0;

  // Data e fundit është dita e kthimit në punë, prandaj nuk përfshihet në pushim.
  while (current < end) {
    const weekday = current.getDay();
    const dateKey = [
      current.getFullYear(),
      String(current.getMonth() + 1).padStart(2, "0"),
      String(current.getDate()).padStart(2, "0"),
    ].join("-");
    if (weekday !== 0 && weekday !== 6 && !cache.holidays.has(dateKey)) days++;
    current.setDate(current.getDate() + 1);
  }

  cache.values.set(key, days);
  return days;
}

const balances = computed(() => {
  if (deductionTotals.value === null) return [];
  const used = new Map<string, { annual: number; sick: number }>();
  for (const request of requests.value) {
    if (
      request.status !== "approved" ||
      !["annual", "sick"].includes(request.leave_type)
    )
      continue;
    const total = used.get(request.employee_id) || { annual: 0, sick: 0 };
    if (request.leave_type === "annual") total.annual += leaveDays(request);
    else total.sick += leaveDays(request);
    used.set(request.employee_id, total);
  }
  const deductions = new Map(
    deductionTotals.value.map((total) => [total.employee_id, total.days]),
  );
  return leaveProfiles.value.map((profile) => {
    const { annual: annualUsed, sick: sickUsed } = used.get(profile.id) || {
      annual: 0,
      sick: 0,
    };
    const disciplinaryDays = deductions.get(profile.id) || 0;
    const annual = annualLeaveBalance(
      profile.annual_leave_days,
      annualUsed,
      disciplinaryDays,
    );
    return {
      ...profile,
      annualUsed,
      disciplinaryDays,
      annualRemaining: annual.remaining,
      compensationDays: annual.compensationDays,
      sickUsed,
      sickRemaining: Math.max(0, 20 - sickUsed),
    };
  });
});
const { page: balancesPage, pageRows: pagedBalances } =
  useHrPagination(balances);

async function loadPage(version: number) {
  try {
    const { data: authData, error: authError } = await supabase.auth.getUser();
    if (version !== loadVersion) return;
    const currentUser = authData.user;
    if (authError || !currentUser?.id)
      throw new Error("Sesioni ka skaduar. Kyçu përsëri në aplikacion.");

    // Independent reads run together. Hidden balance data is loaded on demand.
    const results = await Promise.allSettled([
      workflow.init(),
      (async () => {
        const rows = await workflow.cases("leave");
        if (version === loadVersion) caseRows.value = rows;
      })(),
      (async () => {
        const { data: holidays, error } = await supabase
          .from("official_holidays")
          .select("holiday_date");
        if (error && error.code !== "42P01") throw error;
        if (version === loadVersion)
          officialHolidayDates.value = new Set(
            ((holidays || []) as OfficialHoliday[]).map((h) => h.holiday_date),
          );
      })(),
      (async () => {
        const { data: profile, error } = await supabase
          .from("profiles")
          .select(
            "role, email, phone, full_name, contract_date, annual_leave_days",
          )
          .eq("id", currentUser.id)
          .single();
        if (error || !profile)
          throw error || new Error("Profili nuk u ngarkua.");
        if (version !== loadVersion) return;
        ownProfile = { ...profile, id: currentUser.id } as LeaveProfile;
        role.value = profile.role;
        form.email = profile.email || currentUser.email || "";
        form.phone = profile.phone || "";
        // This existence check must not delay the leave list.
        if (profile.role === "user") {
          void workflow
            .hasCases("disciplinary", true)
            .then((exists) => {
              if (version === loadVersion)
                hasOwnDisciplinaryCase.value = exists;
            })
            .catch(() => {
              /* Keep the button hidden when verification fails. */
            });
        }
        const query = supabase
          .from("leave_requests")
          .select(
            "id, employee_id, email, phone, leave_type, start_date, end_date, reason, rejection_reason, medical_certificate_path, status, employee:profiles!leave_requests_employee_id_fkey(full_name,avatar_url)",
          )
          .order("created_at", { ascending: false })
          .order("id");
        if (profile.role === "user") query.eq("employee_id", currentUser.id);
        const rows: LeaveRequest[] = [];
        let count: number;
        do {
          const { data, error } = await query.range(
            rows.length,
            rows.length + 499,
          );
          if (error) throw error;
          count = data?.length || 0;
          rows.push(...((data || []) as LeaveRequest[]));
          if (version !== loadVersion) return;
          if (count < 500) requests.value = rows;
        } while (count === 500);
      })(),
    ]);
    if (version !== loadVersion) return;
    const failed = results.find((result) => result.status === "rejected");
    if (failed?.status === "rejected")
      throw new Error(
        failed.reason?.message ||
          "Pushimet nuk u ngarkuan plotësisht. Provo përsëri.",
      );
  } catch (error: any) {
    if (version !== loadVersion) return;
    errorMessage.value =
      error.message || "Pushimet nuk u ngarkuan. Provo përsëri.";
    balanceSourceError.value =
      "Të dhënat nuk u ngarkuan plotësisht; rifresko Pushimet para llogaritjes së bilancit.";
  } finally {
    if (version === loadVersion) loading.value = false;
  }
}

async function load() {
  const version = ++loadVersion;
  ++balanceVersion;
  balancePending = undefined;
  loading.value = true;
  errorMessage.value = "";
  balanceError.value = "";
  balanceSourceError.value = "";
  balancesLoading.value = balancesModalOpen.value;
  hasOwnDisciplinaryCase.value = false;
  ownProfile = null;
  requests.value = [];
  caseRows.value = [];
  leaveProfiles.value = [];
  deductionTotals.value = null;
  activeLoad = loadPage(version);
  await activeLoad;
  if (version === loadVersion && balancesModalOpen.value) await loadBalances();
}

async function loadBalanceProfiles() {
  if (!canReview.value) return ownProfile ? [ownProfile] : [];
  const rows: LeaveProfile[] = [];
  let count: number;
  do {
    const { data, error } = await supabase
      .from("profiles")
      .select("id, full_name, contract_date, annual_leave_days, role")
      .order("full_name")
      .order("id")
      .range(rows.length, rows.length + 499);
    if (error) throw error;
    count = data?.length || 0;
    rows.push(...((data || []) as LeaveProfile[]));
  } while (count === 500);
  return rows;
}

async function loadBalances() {
  if (balancePending) return balancePending;
  if (deductionTotals.value !== null) return;
  const version = balanceVersion;
  const task = (async () => {
    balancesLoading.value = true;
    balanceError.value = "";
    try {
      await activeLoad;
      if (version !== balanceVersion) return;
      if (balanceSourceError.value) throw new Error(balanceSourceError.value);
      const [deductions, profiles] = await Promise.all([
        $fetch<DisciplinaryDeductionTotal[]>("/api/hr/leave-deductions"),
        loadBalanceProfiles(),
      ]);
      if (version !== balanceVersion) return;
      leaveProfiles.value = profiles;
      deductionTotals.value = deductions;
    } catch (error: any) {
      if (version === balanceVersion)
        balanceError.value =
          error.data?.message ||
          error.message ||
          "Bilanci nuk u ngarkua. Provo përsëri.";
    } finally {
      if (version === balanceVersion) balancesLoading.value = false;
    }
  })();
  balancePending = task;
  await task;
  if (balancePending === task) balancePending = undefined;
}

watch(balancesModalOpen, (open) => {
  if (open) void loadBalances();
});
onBeforeUnmount(() => {
  ++loadVersion;
  ++balanceVersion;
});

function openModal() {
  errorMessage.value = "";
  successMessage.value = "";
  modalOpen.value = true;
}

function onMedicalCertificateChange(event: Event) {
  medicalCertificate.value =
    (event.target as HTMLInputElement).files?.[0] || null;
}

async function submitRequest() {
  errorMessage.value = "";
  if (form.endDate < form.startDate) {
    errorMessage.value =
      "Data e përfundimit duhet të jetë pas datës së fillimit.";
    return;
  }

  if (form.leaveType === "sick" && !medicalCertificate.value) {
    errorMessage.value =
      "Për pushimin mjekësor duhet të ngarkosh vërtetimin e mjekut.";
    return;
  }

  const { data: authData } = await supabase.auth.getUser();
  const currentUser = authData.user;
  if (!currentUser?.id) {
    errorMessage.value = "Sesioni ka skaduar. Kyçu përsëri në aplikacion.";
    return;
  }

  const { data: approvedLeaves, error: approvedLeavesError } = await supabase
    .from("leave_requests")
    .select("start_date, end_date")
    .eq("employee_id", currentUser.id)
    .eq("status", "approved");

  if (approvedLeavesError) {
    errorMessage.value = approvedLeavesError.message;
    return;
  }

  const overlapsApprovedLeave = (approvedLeaves || []).some(
    (leave) =>
      form.startDate < leave.end_date && form.endDate > leave.start_date,
  );

  if (overlapsApprovedLeave) {
    errorMessage.value = "Në këtë periudhë ke tashmë një pushim të aprovuar.";
    return;
  }

  saving.value = true;
  try {
    const payload = new FormData();
    payload.append("leaveType", form.leaveType);
    payload.append("startDate", form.startDate);
    payload.append("endDate", form.endDate);
    payload.append("email", form.email);
    payload.append("phone", form.phone);
    payload.append("reason", form.reason);
    if (medicalCertificate.value)
      payload.append("medicalCertificate", medicalCertificate.value);
    await $fetch("/api/leaves/request", { method: "POST", body: payload });
  } catch (error: any) {
    errorMessage.value =
      error?.data?.statusMessage ||
      error?.data?.message ||
      error?.message ||
      "Kërkesa nuk u dërgua.";
    saving.value = false;
    return;
  }
  saving.value = false;

  modalOpen.value = false;
  medicalCertificate.value = null;
  successMessage.value = "Kërkesa për pushim u dërgua.";
  await load();
}

function leaveTypeLabel(type: LeaveRequest["leave_type"]) {
  return leaveTypes.find((item) => item.value === type)?.label || type;
}

function statusLabel(status: LeaveRequest["status"]) {
  return {
    pending: "Në pritje",
    approved: "Aprovuar",
    rejected: "Refuzuar",
    cancelled: "Anuluar",
  }[status];
}

async function viewMedicalCertificate(request: LeaveRequest) {
  if (!request.medical_certificate_path) return;
  certificateLoadingId.value = request.id;
  const { data, error } = await supabase.storage
    .from("medical-certificates")
    .createSignedUrl(request.medical_certificate_path, 60 * 5);
  certificateLoadingId.value = null;
  if (error || !data?.signedUrl) {
    errorMessage.value =
      error?.message || "Dëshmia mjekësore nuk mund të hapet.";
    return;
  }
  window.open(data.signedUrl, "_blank", "noopener,noreferrer");
}

onMounted(load);
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Pushimet"
      description="Apliko për pushim dhe ndiq çdo hap të shqyrtimit të kërkesës."
      icon="i-lucide-calendar-days"
    >
      <UButton
        label="Apliko për pushim"
        icon="i-lucide-plus"
        @click="openModal"
      />
    </HrPageHeader>
    <HrOverview v-if="canReview" :items="overview" :loading="loading" />
    <div class="flex flex-wrap items-center gap-2">
      <UButton
        v-if="canReview || hasOwnDisciplinaryCase"
        to="/leaves/disciplinary"
        label="Masat disiplinore"
        icon="i-lucide-shield-alert"
        color="neutral"
        variant="outline"
      />
      <UButton
        v-if="canReview"
        to="/leaves/calendar"
        label="Kalendari i pushimeve"
        icon="i-lucide-calendar-range"
        color="neutral"
        variant="soft"
      /><UButton
        :label="canReview ? 'Ditët e pushimit' : 'Bilanci im i pushimit'"
        icon="i-lucide-table"
        color="neutral"
        variant="soft"
        @click="balancesModalOpen = true"
      />
    </div>
    <UAlert
      v-if="successMessage"
      color="success"
      variant="subtle"
      :description="successMessage"
    />
    <UAlert
      v-if="errorMessage"
      color="error"
      variant="subtle"
      title="Gabim"
      :description="errorMessage"
    />
    <UButton
      v-if="errorMessage && !loading"
      label="Provo përsëri"
      icon="i-lucide-refresh-cw"
      color="neutral"
      variant="outline"
      @click="load"
    />

    <div
      v-if="canReview"
      class="hr-filter-panel flex flex-wrap items-center gap-3 border border-default bg-default p-3 sm:p-4"
    >
      <UInput
        v-if="canReview"
        v-model="searchQuery"
        icon="i-lucide-search"
        placeholder="Kërko punëtorin sipas emrit..."
        class="w-full sm:flex-1"
      />
      <USelect
        v-model="stateFilter"
        :items="stateOptions"
        aria-label="Filtro statusin e pushimit"
        class="w-full sm:w-64"
      />
    </div>

    <UCard class="hr-card">
      <template #header
        ><div class="flex items-center justify-between gap-3">
          <div>
            <h3 class="font-semibold text-highlighted">Kërkesat për pushim</h3>
            <p class="mt-1 text-xs text-muted">
              {{ filteredRequests.length }}
              {{
                canReview
                  ? "kërkesa sipas filtrave të zgjedhur."
                  : "kërkesa të tua."
              }}
            </p>
          </div>
          <UIcon
            name="i-lucide-calendar-range"
            class="size-5 text-primary"
          /></div
      ></template>
      <div v-if="loading" class="space-y-3">
        <USkeleton v-for="i in 4" :key="i" class="h-12 w-full" />
      </div>
      <div
        v-else-if="filteredRequests.length === 0"
        class="text-center text-muted"
      >
        <HrEmptyState
          title="Nuk ka kërkesa për pushim"
          :description="
            canReview
              ? 'Provo të ndryshosh filtrat ose të kërkosh me një emër tjetër.'
              : 'Ende nuk ke kërkesa për pushim. Kliko butonin “Apliko për pushim” për të dërguar një kërkesë.'
          "
        />
      </div>
      <div v-else class="hr-table-wrap">
        <table class="hr-data-table w-full min-w-[900px] text-left text-sm">
          <thead class="border-b border-default text-xs uppercase text-muted">
            <tr>
              <th v-if="canPrint" class="w-10 px-3 py-3">
                <UCheckbox
                  :model-value="
                    partiallySelected ? 'indeterminate' : allSelected
                  "
                  aria-label="Zgjidh të gjitha pushimet e dukshme"
                  @update:model-value="toggleAll($event === true)"
                />
              </th>
              <th class="px-4 py-3">Punëtori</th>
              <th class="px-4 py-3">Lloji</th>
              <th class="px-4 py-3">Periudha</th>
              <th class="px-4 py-3">Arsyeja</th>
              <th class="px-4 py-3">Statusi</th>
              <th class="px-4 py-3">Hapi i aprovimit</th>
              <th class="px-4 py-3">Veprime</th>
            </tr>
          </thead>
          <tbody>
            <tr
              v-for="request in pageRows"
              :key="request.id"
              class="border-b border-default transition-colors hover:bg-elevated/50 last:border-0"
              :class="{ 'bg-primary/5': selectedIds.includes(request.id) }"
            >
              <td v-if="canPrint" class="px-3 py-4">
                <UCheckbox
                  :model-value="selectedIds.includes(request.id)"
                  :aria-label="`Zgjidh pushimin ${request.employee?.full_name || ''} ${request.start_date}`"
                  @update:model-value="toggle(request.id, $event === true)"
                />
              </td>
              <td class="px-4 py-4 font-medium text-highlighted">
                <HrPerson
                  :name="request.employee?.full_name || 'Punëtori'"
                  :employee-id="request.employee_id"
                  :photo="request.employee?.avatar_url"
                />
              </td>
              <td class="px-4 py-4 text-muted">
                {{ leaveTypeLabel(request.leave_type) }}
              </td>
              <td class="whitespace-nowrap px-4 py-4 tabular-nums text-muted">
                {{ request.start_date }} – {{ request.end_date }}
                <span class="mt-1 block text-xs"
                  >{{ leaveDays(request) }} ditë pune · kthimi
                  {{ request.end_date }}</span
                >
              </td>
              <td class="max-w-xs px-4 py-4 text-muted">
                <span>{{ request.reason || "—" }}</span
                ><span
                  v-if="
                    request.status === 'rejected' && request.rejection_reason
                  "
                  class="mt-1 block text-xs text-error"
                  >Refuzim: {{ request.rejection_reason }}</span
                >
                <UButton
                  v-if="request.medical_certificate_path"
                  size="xs"
                  icon="i-lucide-file-image"
                  label="Shiko dëshminë"
                  color="neutral"
                  variant="soft"
                  :loading="certificateLoadingId === request.id"
                  @click="viewMedicalCertificate(request)"
                />
              </td>
              <td class="px-4 py-4">
                <HrStateBadge
                  v-if="caseMap.get(request.id)"
                  :state="caseMap.get(request.id)!.state"
                />
                <UBadge
                  v-else
                  class="rounded-full px-2.5 py-1 font-medium"
                  :color="
                    request.status === 'approved'
                      ? 'success'
                      : request.status === 'rejected'
                        ? 'error'
                        : 'warning'
                  "
                  variant="subtle"
                  >{{ statusLabel(request.status) }}</UBadge
                >
              </td>
              <td class="px-4 py-4 text-muted">
                <HrApprovalSteps
                  v-if="caseMap.get(request.id)"
                  :item="caseMap.get(request.id)!"
                />
                <span v-else>—</span>
              </td>
              <td class="px-4 py-4">
                <UButton
                  v-if="caseMap.get(request.id)"
                  label="Shiko"
                  icon="i-lucide-eye"
                  variant="soft"
                  @click="
                    selectedCaseId = caseMap.get(request.id)!.id;
                    caseModalOpen = true;
                  "
                />
                <span v-else class="text-muted">—</span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <template #footer
        ><HrTableFooter
          v-model:page="page"
          :count="selectedLeaves.length"
          :total="filteredRequests.length"
          @clear="clearSelection"
          @print="printLeaves"
      /></template>
    </UCard>

    <UModal
      v-model:open="balancesModalOpen"
      title="Ditët e mbetura të pushimit"
      :ui="{ content: 'max-w-6xl' }"
    >
      <template #body>
        <div
          v-if="balancesLoading"
          class="space-y-3"
          role="status"
          aria-label="Duke ngarkuar bilancin"
        >
          <USkeleton v-for="i in 3" :key="i" class="h-12 w-full" />
        </div>
        <div v-else-if="balanceError" class="space-y-3">
          <UAlert color="error" :description="balanceError" />
          <UButton
            label="Provo përsëri"
            icon="i-lucide-refresh-cw"
            color="neutral"
            variant="outline"
            @click="balanceSourceError ? load() : loadBalances()"
          />
        </div>
        <div v-else class="overflow-x-auto rounded-lg border border-default">
          <table
            class="w-full min-w-[950px] text-left text-sm"
            aria-label="Bilanci i pushimeve"
          >
            <thead
              class="border-b border-default bg-elevated text-xs uppercase text-muted"
            >
              <tr>
                <th class="px-4 py-3">Punëtori</th>
                <th class="px-4 py-3">Roli</th>
                <th class="px-4 py-3">Data e kontratës</th>
                <th class="px-4 py-3">Vjetor total</th>
                <th class="px-4 py-3">Vjetor i përdorur</th>
                <th class="px-4 py-3">Zbritje disiplinore</th>
                <th class="px-4 py-3">Vjetor i mbetur</th>
                <th class="px-4 py-3">Mjekësor i përdorur</th>
                <th class="px-4 py-3">Mjekësor i mbetur</th>
              </tr>
            </thead>
            <tbody>
              <tr
                v-for="balance in pagedBalances"
                :key="balance.id"
                class="border-b border-default last:border-0"
              >
                <td class="px-4 py-4 font-medium text-highlighted">
                  {{ balance.full_name || "Pa emër" }}
                </td>
                <td class="px-4 py-4">
                  <UBadge color="neutral" variant="subtle">{{
                    balance.role === "user"
                      ? "Përdorues"
                      : balance.role === "manager"
                        ? "HR"
                        : "Drejtor"
                  }}</UBadge>
                </td>
                <td class="px-4 py-4 text-muted">
                  {{ balance.contract_date || "—" }}
                </td>
                <td class="px-4 py-4 text-muted">
                  {{ balance.annual_leave_days }} ditë
                </td>
                <td class="px-4 py-4 text-muted">
                  {{ balance.annualUsed }} ditë
                </td>
                <td class="px-4 py-4 text-muted">
                  {{ balance.disciplinaryDays }} ditë
                </td>
                <td
                  class="px-4 py-4 font-semibold"
                  :class="
                    balance.annualRemaining < 0 ? 'text-error' : 'text-primary'
                  "
                >
                  {{ balance.annualRemaining }} ditë
                  <p
                    v-if="balance.compensationDays"
                    class="mt-1 text-xs font-normal"
                  >
                    {{ balance.compensationDays }} ditë për kompensim me punë
                  </p>
                </td>
                <td class="px-4 py-4 text-muted">
                  {{ balance.sickUsed }} ditë
                </td>
                <td class="px-4 py-4 font-semibold text-success">
                  {{ balance.sickRemaining }} ditë
                </td>
              </tr>
              <tr v-if="!balances.length">
                <td colspan="9" class="px-4 py-8 text-center text-muted">
                  Nuk ka punëtorë.
                </td>
              </tr>
            </tbody>
          </table>
        </div>
        <HrTableFooter
          v-if="!balancesLoading && !balanceError"
          v-model:page="balancesPage"
          :total="balances.length"
          :printing="false"
          test-id="leave-balances-footer"
          class="mt-4"
        />
      </template>
    </UModal>

    <UModal
      v-model:open="modalOpen"
      title="Apliko për pushim"
      description="Kërkesa do t'i dërgohet HR-së për shqyrtim. Data e fundit është dita e kthimit në punë."
    >
      <template #body
        ><form class="space-y-4" @submit.prevent="submitRequest">
          <UFormField label="Lloji i pushimit"
            ><USelect
              v-model="form.leaveType"
              :items="leaveTypes"
              class="w-full"
          /></UFormField>
          <div class="grid gap-4 sm:grid-cols-2">
            <UFormField label="Nga" required
              ><UInput
                v-model="form.startDate"
                type="date"
                class="w-full" /></UFormField
            ><UFormField label="Data e kthimit në punë" required
              ><UInput v-model="form.endDate" type="date" class="w-full"
            /></UFormField>
          </div>
          <div class="grid gap-4 sm:grid-cols-2">
            <UFormField label="Email" required
              ><UInput
                v-model="form.email"
                type="email"
                placeholder="email@atomx-solutions.com"
                class="w-full" /></UFormField
            ><UFormField label="Nr. i telefonit"
              ><UInput
                v-model="form.phone"
                type="tel"
                placeholder="+383..."
                class="w-full"
            /></UFormField>
          </div>
          <UFormField label="Arsyeja"
            ><UTextarea
              v-model="form.reason"
              placeholder="Shkruaj arsyen e pushimit..."
              class="w-full"
          /></UFormField>
          <UFormField
            v-if="form.leaveType === 'sick'"
            label="Vërtetimi mjekësor"
            description="Ngarko foton ose PDF-in e lëshuar nga mjeku."
            required
          >
            <input
              type="file"
              accept="image/*,.pdf"
              required
              class="block w-full rounded-md border border-default bg-default px-3 py-2 text-sm text-highlighted file:mr-3 file:rounded file:border-0 file:bg-primary file:px-3 file:py-1 file:text-white"
              @change="onMedicalCertificateChange"
            />
          </UFormField>
          <div class="flex justify-end gap-3 pt-3">
            <UButton
              color="neutral"
              variant="ghost"
              label="Anulo"
              type="button"
              @click="modalOpen = false"
            /><UButton type="submit" label="Dërgo kërkesën" :loading="saving" />
          </div></form
      ></template>
    </UModal>

    <USlideover
      v-model:open="caseModalOpen"
      title="Shqyrtimi i kërkesës për pushim"
      description="Detajet, vendimi dhe historiku i kërkesës."
      :ui="{
        content: 'w-full sm:max-w-2xl',
        body: 'bg-elevated/30 p-0 sm:p-0 overflow-hidden flex min-h-0 flex-col',
      }"
      ><template #body
        ><HrCaseReview
          v-if="selectedCaseId"
          :case-id="selectedCaseId"
          @close="caseModalOpen = false"
          @changed="load" /></template
    ></USlideover>
  </section>
</template>
