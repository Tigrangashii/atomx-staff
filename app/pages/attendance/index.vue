<script setup lang="ts">
import { readAllRows } from "~~/shared/utils/read-all-rows";
type Role = "owner" | "manager" | "user";
type Attendance = {
  id: string;
  employee_id: string;
  work_date: string;
  check_in: string | null;
  break_out: string | null;
  break_in: string | null;
  check_out: string | null;
  notes: string | null;
  employee?: {
    full_name: string;
    role?: Role;
    avatar_url: string | null;
  } | null;
};
type Employee = { id: string; full_name: string; role: Role };
type CompanySettings = {
  work_start_time: string;
  work_end_time: string;
  break_minutes: number;
};
type TimeField = "break_out" | "break_in" | "check_out";

definePageMeta({ middleware: ["auth"] });

const supabase = useSupabaseClient();
const today = new Date().toISOString().slice(0, 10);
const current = ref<Attendance | null>(null);
const records = ref<Attendance[]>([]);
const { page: recordsPage, pageRows: pagedRecords } = useHrPagination(records);
const employees = ref<Employee[]>([]);
const companySettings = ref<CompanySettings>({
  work_start_time: "08:00",
  work_end_time: "17:00",
  break_minutes: 60,
});
const role = ref<Role>("user");
const loading = ref(true);
const saving = ref(false);
const errorMessage = ref("");
const reviewModalOpen = ref(false);
const monthlyModalOpen = ref(false);
const monthlyRecords = ref<Attendance[]>([]);
const teamLoading = ref(false);
const monthlyLoading = ref(false);
const teamError = ref("");
const monthlyError = ref("");
let loadVersion = 0;
let dailyVersion = 0;
let monthlyVersion = 0;
let employeesPending: Promise<void> | undefined;
let employeesReady = false;
const filters = reactive({ workDate: today, employeeId: "all" });
const monthlyFilters = reactive({
  month: today.slice(0, 7),
  employeeId: "all",
});
const canReview = computed(
  () => role.value === "owner" || role.value === "manager",
);
const employeeItems = computed(() => [
  { label: "Të gjithë punëtorët", value: "all" },
  ...employees.value.map((employee) => ({
    label: employee.full_name,
    value: employee.id,
  })),
]);
const daySteps = computed(() => [
  {
    label: "Hyrja në punë",
    icon: "i-lucide-log-in",
    value: current.value?.check_in,
  },
  {
    label: "Dalja në pauzë",
    icon: "i-lucide-coffee",
    value: current.value?.break_out,
  },
  {
    label: "Kthimi nga pauza",
    icon: "i-lucide-play",
    value: current.value?.break_in,
  },
  {
    label: "Dalja nga puna",
    icon: "i-lucide-log-out",
    value: current.value?.check_out,
  },
]);
const nextStepIndex = computed(() =>
  daySteps.value.findIndex((step) => !step.value),
);
const nextStepHint = computed(() => {
  if (!current.value) return "Regjistro hyrjen për të filluar ditën e punës.";
  if (!current.value.break_out)
    return "Kur të fillosh pauzën, regjistro daljen këtu.";
  if (!current.value.break_in)
    return "Regjistro kthimin për të vazhduar ditën e punës.";
  if (!current.value.check_out)
    return "Në përfundim të orarit, regjistro daljen nga puna.";
  return "Të gjitha regjistrimet e sotme janë ruajtur.";
});

function time(value: string | null) {
  return value
    ? new Date(value).toLocaleTimeString("en-US", {
        hour: "2-digit",
        minute: "2-digit",
        hour12: true,
      })
    : "—";
}

function workMinutes(record: Attendance | null) {
  if (!record?.check_in || !record.check_out) return null;
  let minutes =
    (Date.parse(record.check_out) - Date.parse(record.check_in)) / 60000;
  // Pauza standarde zbritet gjithmonë. Nëse pauza reale është më e gjatë,
  // zbritet koha reale e pauzës; pauza më e shkurtër se standardi nuk krijon orë shtesë.
  const standardBreakMinutes = Math.max(
    0,
    Number(companySettings.value.break_minutes) || 0,
  );
  let breakMinutes = standardBreakMinutes;
  if (record.break_out && record.break_in) {
    const actualBreakMinutes =
      (Date.parse(record.break_in) - Date.parse(record.break_out)) / 60000;
    breakMinutes = Math.max(standardBreakMinutes, actualBreakMinutes);
  }
  minutes -= breakMinutes;
  return Math.max(0, Math.round(minutes));
}

function workHours(record: Attendance | null) {
  const minutes = workMinutes(record);
  if (minutes === null) return "—";
  return `${Math.floor(minutes / 60)} orë ${minutes % 60} min`;
}

function overtimeMinutes(record: Attendance | null) {
  const minutes = workMinutes(record);
  if (minutes === null) return null;
  return Math.max(0, minutes - 8 * 60);
}

function overtimeHours(record: Attendance | null) {
  const minutes = overtimeMinutes(record);
  if (minutes === null) return "—";
  return `${Math.floor(minutes / 60)} orë ${minutes % 60} min`;
}

function lateMinutes(record: Attendance | null) {
  if (!record?.check_in) return null;
  const actual = new Date(record.check_in);
  const [hours = 0, minutes = 0] = companySettings.value.work_start_time
    .slice(0, 5)
    .split(":")
    .map(Number);
  const planned = new Date(actual);
  planned.setHours(hours, minutes, 0, 0);
  // Count only complete minutes: 08:00:40 is still on time.
  return Math.max(
    0,
    Math.floor((actual.getTime() - planned.getTime()) / 60000),
  );
}

function attendanceStatus(record: Attendance | null) {
  const late = lateMinutes(record);
  return late && late > 0 ? `Vonesë ${late} min` : "Në kohë";
}

function formatTotalMinutes(minutes: number) {
  return `${Math.floor(minutes / 60)} orë ${minutes % 60} min`;
}

function lateLabel(record: Attendance | null) {
  const minutes = lateMinutes(record);
  return minutes && minutes > 0
    ? `Vonesë ${formatTotalMinutes(minutes)}`
    : "Në kohë";
}

const monthlySummary = computed(() => {
  const summary = new Map<
    string,
    {
      employeeId: string;
      name: string;
      days: number;
      workMinutes: number;
      overtimeMinutes: number;
    }
  >();
  for (const record of monthlyRecords.value) {
    const item = summary.get(record.employee_id) || {
      employeeId: record.employee_id,
      name: record.employee?.full_name || "—",
      days: 0,
      workMinutes: 0,
      overtimeMinutes: 0,
    };
    const worked = workMinutes(record) || 0;
    item.days += 1;
    item.workMinutes += worked;
    item.overtimeMinutes += Math.max(0, worked - 8 * 60);
    summary.set(record.employee_id, item);
  }
  return [...summary.values()].sort((a, b) => a.name.localeCompare(b.name));
});
const { page: monthlyPage, pageRows: pagedMonthlySummary } =
  useHrPagination(monthlySummary);

async function loadEmployees() {
  if (employeesReady) return;
  if (employeesPending) return employeesPending;
  const task = (async () => {
    const rows = await readAllRows<Employee>((from, to) =>
      supabase
        .from("profiles")
        .select("id, full_name, role")
        .order("full_name")
        .order("id")
        .range(from, to),
    );
    employees.value = rows;
    employeesReady = true;
  })();
  employeesPending = task;
  try {
    await task;
  } finally {
    if (employeesPending === task) employeesPending = undefined;
  }
}

async function loadTeamRecords() {
  if (!canReview.value) return;
  const version = ++dailyVersion;
  const requested = { ...filters };
  teamLoading.value = true;
  teamError.value = "";
  try {
    let query = supabase
      .from("attendance")
      .select(
        "id, employee_id, work_date, check_in, break_out, break_in, check_out, notes, employee:profiles!attendance_employee_id_fkey(full_name, role, avatar_url)",
      )
      .eq("work_date", requested.workDate)
      .order("work_date", { ascending: false })
      .order("check_in", { ascending: true })
      .order("id");

    if (requested.employeeId !== "all")
      query = query.eq("employee_id", requested.employeeId);
    const [rows] = await Promise.all([
      readAllRows<Attendance>((from, to) => query.range(from, to)),
      loadEmployees(),
    ]);
    if (version === dailyVersion) records.value = rows;
  } catch (error: any) {
    if (version === dailyVersion)
      teamError.value = error.message || "Regjistrimet nuk u ngarkuan.";
  } finally {
    if (version === dailyVersion) teamLoading.value = false;
  }
}

async function loadMonthlyRecords() {
  if (!canReview.value) return;
  const version = ++monthlyVersion;
  const requested = { ...monthlyFilters };
  monthlyLoading.value = true;
  monthlyError.value = "";
  try {
    const start = `${requested.month}-01`;
    const [year = 1970, month = 1] = requested.month.split("-").map(Number);
    const lastDay = new Date(year, month, 0).getDate();
    const end = `${requested.month}-${String(lastDay).padStart(2, "0")}`;
    let query = supabase
      .from("attendance")
      .select(
        "id, employee_id, work_date, check_in, break_out, break_in, check_out, notes, employee:profiles!attendance_employee_id_fkey(full_name, role, avatar_url)",
      )
      .gte("work_date", start)
      .lte("work_date", end)
      .order("work_date", { ascending: true })
      .order("id");
    if (requested.employeeId !== "all")
      query = query.eq("employee_id", requested.employeeId);
    const [rows] = await Promise.all([
      readAllRows<Attendance>((from, to) => query.range(from, to)),
      loadEmployees(),
    ]);
    if (version === monthlyVersion) monthlyRecords.value = rows;
  } catch (error: any) {
    if (version === monthlyVersion)
      monthlyError.value = error.message || "Raporti mujor nuk u ngarkua.";
  } finally {
    if (version === monthlyVersion) monthlyLoading.value = false;
  }
}

async function load() {
  const version = ++loadVersion;
  loading.value = true;
  errorMessage.value = "";
  try {
    const { data: authData, error: authError } = await supabase.auth.getUser();
    if (authError || !authData.user?.id)
      throw new Error("Sesioni ka skaduar. Kyçu përsëri.");
    const authUser = authData.user;
    const [profileResult, settingsResult, ownResult] = await Promise.all([
      supabase
        .from("profiles")
        .select("role")
        .eq("id", authUser.id)
        .maybeSingle(),
      supabase
        .from("company_settings")
        .select("work_start_time, work_end_time, break_minutes")
        .eq("id", 1)
        .maybeSingle(),
      supabase
        .from("attendance")
        .select(
          "id, employee_id, work_date, check_in, break_out, break_in, check_out, notes",
        )
        .eq("employee_id", authUser.id)
        .eq("work_date", today)
        .maybeSingle(),
    ]);
    if (version !== loadVersion) return;
    if (profileResult.error) throw profileResult.error;
    if (ownResult.error) throw ownResult.error;
    if (
      settingsResult.error &&
      !settingsResult.error.message.includes("company_settings")
    )
      throw settingsResult.error;
    role.value = (profileResult.data?.role || "user") as Role;
    if (settingsResult.data)
      companySettings.value = settingsResult.data as CompanySettings;
    current.value = ownResult.data as Attendance | null;
    // Staff datasets are only needed in their dialogs, not on every clock action.
  } catch (error: any) {
    if (version === loadVersion)
      errorMessage.value = error?.message || "Nuk u ngarkuan të dhënat.";
  } finally {
    if (version === loadVersion) loading.value = false;
  }
}

async function checkIn() {
  errorMessage.value = "";
  const { data: authData } = await supabase.auth.getUser();
  const authUser = authData.user;
  if (!authUser?.id) {
    errorMessage.value = "Sesioni ka skaduar. Kyçu përsëri në aplikacion.";
    return;
  }
  saving.value = true;
  const { error } = await supabase.from("attendance").insert({
    employee_id: authUser.id,
    work_date: today,
    check_in: new Date().toISOString(),
  });
  saving.value = false;
  // Already clocked in from another device: show that record instead.
  if (error?.code === "23505") {
    await load();
    errorMessage.value = ALREADY_RECORDED;
  } else if (error) errorMessage.value = error.message;
  else await load();
}

const ALREADY_RECORDED =
  "Ky hap është regjistruar tashmë nga një pajisje tjetër. Ora e parë u ruajt.";

async function setTime(field: TimeField) {
  if (!current.value) return;
  saving.value = true;
  errorMessage.value = "";
  // Writes only an empty field, so an out-of-date screen (the phone recorded it
  // first) can never replace the time that is already there.
  const { data, error } = await supabase
    .from("attendance")
    .update({ [field]: new Date().toISOString() } as Partial<
      Record<TimeField, string>
    >)
    .eq("id", current.value.id)
    .is(field, null)
    .select("id");
  saving.value = false;
  if (error) errorMessage.value = error.message;
  else {
    await load();
    if (!data?.length) errorMessage.value = ALREADY_RECORDED;
  }
}

/** Picks up what another device recorded when this screen is looked at again. */
async function refreshOwnDay() {
  if (document.visibilityState !== "visible" || loading.value || saving.value)
    return;
  const version = loadVersion;
  const { data: authData } = await supabase.auth.getSession();
  const userId = authData.session?.user.id;
  if (!userId) return;
  const { data, error } = await supabase
    .from("attendance")
    .select(
      "id, employee_id, work_date, check_in, break_out, break_in, check_out, notes",
    )
    .eq("employee_id", userId)
    .eq("work_date", today)
    .maybeSingle();
  // A newer load or a click in progress wins.
  if (!error && version === loadVersion && !saving.value)
    current.value = data as Attendance | null;
}

function status(record: Attendance | null) {
  if (!record) return "Pa filluar";
  if (record.check_out) return "Përfunduar";
  if (record.break_in) return "Në punë";
  if (record.break_out) return "Në pauzë";
  return "Në punë";
}

onMounted(() => {
  void load();
  document.addEventListener("visibilitychange", refreshOwnDay);
  window.addEventListener("focus", refreshOwnDay);
});

watch(
  [reviewModalOpen, () => filters.workDate, () => filters.employeeId],
  () => {
    if (!canReview.value || !reviewModalOpen.value) return;
    void loadTeamRecords();
  },
);

watch(
  [
    monthlyModalOpen,
    () => monthlyFilters.month,
    () => monthlyFilters.employeeId,
  ],
  () => {
    if (!canReview.value || !monthlyModalOpen.value) return;
    void loadMonthlyRecords();
  },
);
onBeforeUnmount(() => {
  document.removeEventListener("visibilitychange", refreshOwnDay);
  window.removeEventListener("focus", refreshOwnDay);
  ++loadVersion;
  ++dailyVersion;
  ++monthlyVersion;
});
</script>

<template>
  <section class="hr-page attendance-page space-y-5">
    <HrPageHeader
      title="Hyrje / Dalje"
      description="Regjistro ditën e punës, pauzën dhe përfundimin e orarit."
      icon="i-lucide-clock-3"
    >
      <UButton
        v-if="canReview"
        label="Raportet Ditore"
        icon="i-lucide-calendar-days"
        color="neutral"
        variant="outline"
        @click="reviewModalOpen = true"
      />
      <UButton
        v-if="canReview"
        label="Raporti mujor"
        icon="i-lucide-chart-column"
        variant="soft"
        @click="monthlyModalOpen = true"
      />
      <UButton
        label="Rifresko"
        icon="i-lucide-refresh-cw"
        color="neutral"
        variant="outline"
        :loading="loading"
        :disabled="saving"
        @click="load"
        class="w-flex justify-end"
      />
    </HrPageHeader>

    <UAlert
      v-if="errorMessage"
      color="error"
      variant="subtle"
      title="Gabim"
      :description="errorMessage"
    />

    <div class="attendance-layout">
      <UCard class="hr-card min-w-0">
        <template #header>
          <div class="flex flex-wrap items-center justify-between gap-3">
            <div class="flex items-center gap-3">
              <span class="attendance-heading-icon" aria-hidden="true"
                ><UIcon name="i-lucide-calendar-check-2" class="size-5"
              /></span>
              <div>
                <h3 class="font-semibold text-highlighted">Dita ime e punës</h3>
                <p class="mt-1 text-xs text-muted">
                  <time :datetime="today">{{ today }}</time>
                </p>
              </div>
            </div>
            <UBadge
              v-if="!loading"
              :color="
                current?.check_out
                  ? 'success'
                  : status(current) === 'Në pauzë'
                    ? 'warning'
                    : current
                      ? 'primary'
                      : 'neutral'
              "
              variant="subtle"
              class="rounded-full"
              data-testid="attendance-status"
            >
              {{ status(current) }}
            </UBadge>
          </div>
        </template>
        <div
          v-if="loading"
          class="space-y-4"
          role="status"
          aria-label="Duke ngarkuar orarin"
        >
          <USkeleton class="h-32 w-full" />
          <USkeleton class="h-20 w-full" />
        </div>
        <div v-else class="space-y-6">
          <ol class="attendance-steps" aria-label="Hapat e ditës së punës">
            <li
              v-for="(step, index) in daySteps"
              :key="step.label"
              class="attendance-step"
              :class="{
                'is-done': Boolean(step.value),
                'is-next': index === nextStepIndex,
              }"
              :aria-current="index === nextStepIndex ? 'step' : undefined"
            >
              <div class="flex items-center justify-between gap-2">
                <span class="attendance-step-icon" aria-hidden="true"
                  ><UIcon
                    :name="step.value ? 'i-lucide-check' : step.icon"
                    class="size-5"
                /></span>
                <span class="text-xs tabular-nums text-muted"
                  >0{{ index + 1 }}</span
                >
              </div>
              <p class="mt-5 text-xs font-medium text-muted">
                {{ step.label }}
              </p>
              <p
                class="mt-1 text-xl font-semibold tabular-nums text-highlighted"
              >
                {{ time(step.value || null) }}
              </p>
              <p
                class="mt-2 text-xs"
                :class="step.value ? 'text-success' : 'text-muted'"
              >
                {{
                  step.value
                    ? "U regjistrua"
                    : index === nextStepIndex
                      ? "Hapi i radhës"
                      : "Në pritje"
                }}
              </p>
            </li>
          </ol>
          <div
            v-if="lateMinutes(current) && lateMinutes(current)! > 0"
            class="flex items-center gap-2 text-sm font-medium text-warning mt-2"
          >
            <UIcon name="i-lucide-triangle-alert" class="size-4 shrink-0" />{{
              lateLabel(current)
            }}
          </div>
          <div class="attendance-action-panel">
            <div class="min-w-0">
              <p class="text-sm font-semibold text-highlighted">
                {{
                  current?.check_out
                    ? "Dita e punës përfundoi"
                    : "Regjistrimi i radhës"
                }}
              </p>
              <p class="mt-1 text-xs leading-relaxed text-muted">
                {{ nextStepHint }}
              </p>
            </div>
            <div class="attendance-action">
              <UButton
                v-if="!current"
                label="Hyrja në punë"
                icon="i-lucide-log-in"
                :loading="saving"
                @click="checkIn"
              />
              <UButton
                v-else-if="!current.break_out"
                label="Dalja në pauzë"
                icon="i-lucide-coffee"
                :loading="saving"
                @click="setTime('break_out')"
              />
              <UButton
                v-else-if="!current.break_in"
                label="Kthimi nga pauza"
                icon="i-lucide-play"
                :loading="saving"
                @click="setTime('break_in')"
              />
              <UButton
                v-else-if="!current.check_out"
                label="Dalja nga puna"
                icon="i-lucide-log-out"
                :loading="saving"
                @click="setTime('check_out')"
              />
              <UBadge v-else color="success" variant="subtle" class="px-4 py-2"
                >Dita u kompletua</UBadge
              >
            </div>
          </div>
        </div>
      </UCard>
      <UCard class="hr-card min-w-0">
        <template #header>
          <div class="flex items-center gap-2.5">
            <UIcon name="i-lucide-timer" class="size-5 text-primary" />
            <h3 class="font-semibold text-highlighted">Orari & përmbledhja</h3>
          </div>
        </template>
        <div v-if="loading" class="space-y-3">
          <USkeleton v-for="i in 3" :key="i" class="h-8 w-full" />
        </div>
        <div v-else>
          <dl class="attendance-summary">
            <div>
              <dt>Orari i planifikuar</dt>
              <dd>
                {{ companySettings.work_start_time.slice(0, 5) }} –
                {{ companySettings.work_end_time.slice(0, 5) }}
              </dd>
            </div>
            <div>
              <dt>Pauza standarde</dt>
              <dd>{{ companySettings.break_minutes }} min</dd>
            </div>
            <div>
              <dt>Orë pune të përfunduara</dt>
              <dd>{{ workHours(current) }}</dd>
            </div>
            <div>
              <dt>Orë shtesë</dt>
              <dd class="text-primary">{{ overtimeHours(current) }}</dd>
            </div>
          </dl>
          <div
            class="mt-5 flex items-start gap-2 rounded-xl bg-elevated/50 p-3 text-xs leading-relaxed text-muted"
          >
            <UIcon name="i-lucide-info" class="mt-0.5 size-4 shrink-0" />
            <p>
              Orët llogariten pas daljes nga puna, duke zbritur pauzën. Orët
              shtesë janë koha e punës mbi 8 orë.
            </p>
          </div>
        </div>
      </UCard>
    </div>

    <UModal
      v-model:open="reviewModalOpen"
      title="Hyrjet dhe daljet e punëtorëve"
      :ui="{ content: 'max-w-7xl' }"
    >
      <template #body>
        <div class="space-y-5">
          <div
            class="hr-filter-panel grid gap-3 border border-default bg-elevated/30 p-3 sm:grid-cols-2"
          >
            <UFormField label="Data"
              ><UInput v-model="filters.workDate" type="date" class="w-full"
            /></UFormField>
            <UFormField label="Punëtori"
              ><USelect
                v-model="filters.employeeId"
                :items="employeeItems"
                class="w-full"
            /></UFormField>
          </div>
          <USkeleton v-if="teamLoading" class="h-40 w-full" />
          <div v-else-if="teamError" class="space-y-3">
            <UAlert color="error" :description="teamError" />
            <UButton label="Provo përsëri" @click="loadTeamRecords" />
          </div>
          <div v-else class="hr-table-wrap max-h-[55vh] overflow-auto">
            <table
              class="hr-data-table w-full min-w-[1050px] text-left text-sm"
              aria-label="Regjistrimet ditore të orarit"
            >
              <thead
                class="sticky top-0 border-b border-default bg-elevated text-xs uppercase text-muted"
              >
                <tr>
                  <th class="px-4 py-3">Punëtori</th>
                  <th class="px-4 py-3">Data</th>
                  <th class="px-4 py-3">Hyrja</th>
                  <th class="px-4 py-3">Dalja në pauzë</th>
                  <th class="px-4 py-3">Kthimi</th>
                  <th class="px-4 py-3">Dalja nga puna</th>
                  <th class="px-4 py-3">Orari i punës</th>
                  <th class="px-4 py-3">Orë shtesë</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="record in pagedRecords"
                  :key="record.id"
                  class="border-b border-default last:border-0"
                >
                  <td class="px-4 py-4 text-highlighted">
                    <HrPerson
                      :name="record.employee?.full_name || '—'"
                      :employee-id="record.employee_id"
                      :photo="record.employee?.avatar_url"
                    />
                  </td>
                  <td class="px-4 py-4 text-muted">{{ record.work_date }}</td>
                  <td class="px-4 py-4 text-muted">
                    {{ time(record.check_in) }}
                  </td>
                  <td class="px-4 py-4 text-muted">
                    {{ time(record.break_out) }}
                  </td>
                  <td class="px-4 py-4 text-muted">
                    {{ time(record.break_in) }}
                  </td>
                  <td class="px-4 py-4 text-muted">
                    {{ time(record.check_out) }}
                  </td>
                  <td class="px-4 py-4 font-medium text-highlighted">
                    {{ workHours(record) }}
                  </td>
                  <td class="px-4 py-4 font-medium text-primary">
                    {{ overtimeHours(record) }}
                  </td>
                </tr>
                <tr v-if="!records.length">
                  <td colspan="8" class="px-4 py-8 text-center text-muted">
                    Nuk ka regjistrime.
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
          <HrTableFooter
            v-if="!teamLoading && !teamError"
            v-model:page="recordsPage"
            :total="records.length"
            :printing="false"
            test-id="attendance-daily-footer"
          />
        </div>
      </template>
    </UModal>

    <UModal
      v-model:open="monthlyModalOpen"
      title="Raporti mujor i orëve"
      :ui="{ content: 'max-w-5xl' }"
    >
      <template #body>
        <div class="space-y-5">
          <div
            class="hr-filter-panel grid gap-3 border border-default bg-elevated/30 p-3 sm:grid-cols-2"
          >
            <UFormField label="Muaji"
              ><UInput
                v-model="monthlyFilters.month"
                type="month"
                class="w-full"
            /></UFormField>
            <UFormField label="Punëtori"
              ><USelect
                v-model="monthlyFilters.employeeId"
                :items="employeeItems"
                class="w-full"
            /></UFormField>
          </div>
          <USkeleton v-if="monthlyLoading" class="h-40 w-full" />
          <div v-else-if="monthlyError" class="space-y-3">
            <UAlert color="error" :description="monthlyError" />
            <UButton label="Provo përsëri" @click="loadMonthlyRecords" />
          </div>
          <UAlert
            v-else-if="!monthlyRecords.length"
            color="neutral"
            variant="subtle"
            title="Nuk ka regjistrime për këtë periudhë."
          />
          <div v-else class="hr-table-wrap">
            <table
              class="hr-data-table w-full min-w-[720px] text-left text-sm"
              aria-label="Përmbledhja mujore e orëve"
            >
              <thead
                class="border-b border-default bg-elevated text-xs uppercase text-muted"
              >
                <tr>
                  <th class="px-4 py-3">Punëtori</th>
                  <th class="px-4 py-3">Ditë pune</th>
                  <th class="px-4 py-3">Orë pune</th>
                  <th class="px-4 py-3">Orë shtesë</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="item in pagedMonthlySummary"
                  :key="item.employeeId"
                  class="border-b border-default last:border-0"
                >
                  <td class="px-4 py-4 font-medium text-highlighted">
                    <HrPerson :name="item.name" />
                  </td>
                  <td class="px-4 py-4 text-muted">{{ item.days }}</td>
                  <td class="px-4 py-4 text-highlighted">
                    {{ formatTotalMinutes(item.workMinutes) }}
                  </td>
                  <td class="px-4 py-4 font-semibold text-primary">
                    {{ formatTotalMinutes(item.overtimeMinutes) }}
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
          <p class="text-xs text-muted">
            Orët shtesë llogariten vetëm për kohën reale të punës mbi 8 orë në
            ditë, pas zbritjes së pauzës.
          </p>
          <HrTableFooter
            v-if="!monthlyLoading && !monthlyError"
            v-model:page="monthlyPage"
            :total="monthlySummary.length"
            :printing="false"
            test-id="attendance-monthly-footer"
          />
        </div>
      </template>
    </UModal>
  </section>
</template>

<style scoped>
.attendance-layout {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  align-items: start;
  gap: 20px;
}
.attendance-heading-icon,
.attendance-step-icon {
  display: grid;
  place-items: center;
  width: 38px;
  height: 38px;
  flex-shrink: 0;
  border-radius: 11px;
  color: var(--ui-primary);
  background: var(--primary-soft);
}
.attendance-steps {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 12px;
  padding: 0;
  margin: 0;
  list-style: none;
}
.attendance-step {
  min-width: 0;
  padding: 16px;
  border: 1px solid var(--border);
  border-radius: 13px;
  background: var(--background);
}
.attendance-step.is-next {
  border-color: color-mix(in srgb, var(--ui-primary) 35%, var(--border));
  background: color-mix(in srgb, var(--primary-soft) 45%, var(--surface));
}
.attendance-step.is-done .attendance-step-icon {
  background: color-mix(in srgb, var(--ui-success) 10%, transparent);
  color: var(--ui-success);
}
.attendance-action-panel {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  padding: 16px;
  border: 1px solid var(--border);
  border-radius: 13px;
  background: var(--background);
}
.attendance-action {
  flex-shrink: 0;
}
.attendance-summary {
  display: grid;
  gap: 18px;
  margin: 0;
}
.attendance-summary > div {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: baseline;
  gap: 6px 12px;
}
.attendance-summary dt {
  font-size: 12px;
  color: var(--muted);
}
.attendance-summary dd {
  margin: 0;
  font-size: 13px;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
}
@media (min-width: 768px) {
  .attendance-steps {
    grid-template-columns: repeat(4, minmax(0, 1fr));
  }
}
@media (max-width: 480px) {
  .attendance-step {
    padding: 12px;
  }
  .attendance-action,
  .attendance-action > * {
    width: 100%;
    justify-content: center;
  }
}
</style>
