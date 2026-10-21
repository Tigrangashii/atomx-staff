<script setup lang="ts">
type Role = "owner" | "manager" | "user";
type Entry = {
  id: string;
  check_in: string | null;
  employee?: { full_name: string } | null;
};
type PendingLeave = {
  id: string;
  start_date: string;
  end_date: string;
  employee?: { full_name: string } | null;
};

definePageMeta({ middleware: ["auth"] });

const supabase = useSupabaseClient();
const today = new Date().toISOString().slice(0, 10);
const loading = ref(true);
const errorMessage = ref("");
const fullName = ref("");
const role = ref<Role>("user");
const hasCheckedIn = ref(false);
const todayEntries = ref<Entry[]>([]);
const pendingLeaves = ref<PendingLeave[]>([]);
const activeStaffCount = ref(0);
const pendingLeaveCount = ref(0);
const todayAttendanceCount = ref(0);
const todayReportsCount = ref(0);
const myPendingLeaveCount = ref(0);
const userEntryTime = ref("—");
const currentDateTime = ref(new Date());
let clockTimer: ReturnType<typeof setInterval> | undefined;
const isReviewer = computed(
  () => role.value === "owner" || role.value === "manager",
);
const canSeeDashboard = computed(() => isReviewer.value || hasCheckedIn.value);
const currentDateLabel = computed(() =>
  currentDateTime.value.toLocaleDateString("sq-AL"),
);
const currentTimeLabel = computed(() =>
  currentDateTime.value.toLocaleTimeString("en-US", {
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    hour12: true,
  }),
);
const stats = computed(() =>
  isReviewer.value
    ? [
        {
          label: "Punëtorë aktivë",
          amount: activeStaffCount.value,
          detail: "Në ekip",
          icon: "i-lucide-users-round",
          to: "/staff",
          tone: "blue",
        },
        {
          label: "Pushime në pritje",
          amount: pendingLeaveCount.value,
          detail: "Për shqyrtim",
          icon: "i-lucide-calendar-clock",
          to: "/leaves",
          tone: "amber",
        },
        {
          label: "Hyrje sot",
          amount: todayAttendanceCount.value,
          detail: "Regjistrime",
          icon: "i-lucide-clock-3",
          to: "/attendance",
          tone: "green",
        },
        {
          label: "Raporte të reja",
          amount: todayReportsCount.value,
          detail: "Të dorëzuara sot",
          icon: "i-lucide-file-check-2",
          to: "/reports/team",
          tone: "violet",
        },
      ]
    : [
        {
          label: "Hyrja sot",
          amount: userEntryTime.value,
          detail: "Ora e regjistrimit",
          icon: "i-lucide-clock-3",
          to: "/attendance",
          tone: "green",
        },
        {
          label: "Kërkesa për pushim",
          amount: myPendingLeaveCount.value,
          detail: "Në pritje",
          icon: "i-lucide-calendar-clock",
          to: "/leaves",
          tone: "amber",
        },
        {
          label: "Raporti i sotëm",
          amount: todayReportsCount.value ? "Dorëzuar" : "Pa dorëzuar",
          detail: "Raporti yt ditor",
          icon: "i-lucide-clipboard-check",
          to: "/reports",
          tone: "blue",
        },
      ],
);
const shortcuts = computed(() => [
  {
    title: isReviewer.value ? "Raportet e stafit" : "Raporti ditor",
    description: isReviewer.value
      ? "Shqyrto raportet dhe ndiq përmirësimet."
      : "Përshkruaj punën dhe rezultatet e ditës.",
    icon: "i-lucide-clipboard-list",
    to: isReviewer.value ? "/reports/team" : "/reports",
  },
  {
    title: "Pushimet",
    description: isReviewer.value
      ? "Shiko kërkesat dhe hapat e shqyrtimit."
      : "Apliko për pushim dhe ndiq kërkesat e tua.",
    icon: "i-lucide-calendar-days",
    to: "/leaves",
  },
  {
    title: "Kërkesa për pajisje",
    description: isReviewer.value
      ? "Ndiq kërkesat për pajisje të ekipit."
      : "Dërgo një kërkesë për pajisjet e punës.",
    icon: "i-lucide-laptop",
    to: "/equipment",
  },
]);

async function countRows(
  table: "profiles" | "leave_requests" | "attendance" | "daily_reports",
  filters: Array<[string, string, string]> = [],
) {
  let query = supabase.from(table).select("*", { count: "exact", head: true });
  for (const [column, operator, value] of filters) {
    if (operator === "eq") query = query.eq(column, value);
    if (operator === "gte") query = query.gte(column, value);
  }
  const { count, error } = await query;
  if (error) throw error;
  return count || 0;
}

async function loadDashboard() {
  loading.value = true;
  errorMessage.value = "";
  try {
    const { data: authData, error: authError } = await supabase.auth.getUser();
    if (authError || !authData.user?.id)
      throw new Error("Sesioni ka skaduar. Kyçu përsëri.");
    const authUser = authData.user;
    const [profileResult, attendanceResult] = await Promise.all([
      supabase
        .from("profiles")
        .select("full_name, role")
        .eq("id", authUser.id)
        .maybeSingle(),
      supabase
        .from("attendance")
        .select("check_in")
        .eq("employee_id", authUser.id)
        .eq("work_date", today)
        .maybeSingle(),
    ]);
    const { data: profile, error: profileError } = profileResult;
    if (profileError) throw profileError;
    fullName.value =
      profile?.full_name?.trim() ||
      authUser.user_metadata?.full_name ||
      authUser.email?.split("@")[0] ||
      "përdorues";
    role.value = (profile?.role || "user") as Role;

    const { data: ownAttendance, error: attendanceError } = attendanceResult;
    if (attendanceError) throw attendanceError;
    hasCheckedIn.value = Boolean(ownAttendance?.check_in);

    if (isReviewer.value) {
      const [
        activeStaff,
        pendingLeaveTotal,
        todayAttendance,
        submittedReports,
        entryResult,
        leaveResult,
      ] = await Promise.all([
        countRows("profiles", [["is_active", "eq", "true"]]),
        countRows("leave_requests", [["status", "eq", "pending"]]),
        countRows("attendance", [
          ["work_date", "eq", today],
          ["check_in", "gte", "1900-01-01"],
        ]),
        countRows("daily_reports", [["report_date", "eq", today]]),
        supabase
          .from("attendance")
          .select(
            "id, check_in, employee:profiles!attendance_employee_id_fkey(full_name)",
          )
          .eq("work_date", today)
          .not("check_in", "is", null)
          .order("check_in", { ascending: false })
          .limit(8),
        supabase
          .from("leave_requests")
          .select(
            "id, start_date, end_date, employee:profiles!leave_requests_employee_id_fkey(full_name)",
          )
          .eq("status", "pending")
          .order("created_at", { ascending: false })
          .limit(8),
      ]);
      if (entryResult.error) throw entryResult.error;
      if (leaveResult.error) throw leaveResult.error;
      activeStaffCount.value = activeStaff;
      pendingLeaveCount.value = pendingLeaveTotal;
      todayAttendanceCount.value = todayAttendance;
      todayReportsCount.value = submittedReports;
      todayEntries.value = (entryResult.data || []) as Entry[];
      pendingLeaves.value = (leaveResult.data || []) as PendingLeave[];
    } else if (hasCheckedIn.value) {
      const [myPendingLeaves, todayReports] = await Promise.all([
        countRows("leave_requests", [
          ["employee_id", "eq", authUser.id],
          ["status", "eq", "pending"],
        ]),
        countRows("daily_reports", [
          ["employee_id", "eq", authUser.id],
          ["report_date", "eq", today],
        ]),
      ]);
      userEntryTime.value = ownAttendance?.check_in
        ? new Date(ownAttendance.check_in).toLocaleTimeString("en-US", {
            hour: "2-digit",
            minute: "2-digit",
            hour12: true,
          })
        : "—";
      myPendingLeaveCount.value = myPendingLeaves;
      todayReportsCount.value = todayReports;
    }
  } catch (error: any) {
    console.error("[Dashboard]", error);
    errorMessage.value = error?.message || "Dashboard-i nuk u ngarkua.";
  } finally {
    loading.value = false;
  }
}

onMounted(() => {
  clockTimer = setInterval(() => {
    currentDateTime.value = new Date();
  }, 1000);
  loadDashboard();
});
onBeforeUnmount(() => {
  if (clockTimer) clearInterval(clockTimer);
});
</script>

<template>
  <section class="dashboard-page space-y-6" aria-label="Paneli kryesor">
    <div v-if="errorMessage" class="mb-5">
      <UAlert
        color="error"
        variant="subtle"
        title="Gabim"
        :description="errorMessage"
      />
    </div>

    <header class="dashboard-hero">
      <div class="flex min-w-0 items-start gap-4">
        <span class="dashboard-hero-icon" aria-hidden="true">
          <UIcon name="i-lucide-layout-dashboard" class="size-6" />
        </span>
        <div class="min-w-0">
          <p class="hr-eyebrow">AtomX Staff / Paneli kryesor</p>
          <h2>Dashboard</h2>
          <p class="hr-description">
            {{
              loading
                ? "Përmbledhja e ditës dhe veprimet kryesore në një vend."
                : isReviewer
                  ? "Një pamje e qartë e ekipit dhe punëve që kërkojnë vëmendje."
                  : hasCheckedIn
                    ? "Dita jote e punës, raportet dhe kërkesat në një vend."
                    : "Nise ditën duke regjistruar hyrjen në punë."
            }}
          </p>
        </div>
      </div>
      <div class="dashboard-clock" aria-label="Data dhe ora aktuale">
        <UIcon name="i-lucide-calendar-days" class="size-5 text-primary" />
        <div>
          <p class="text-xs text-muted">{{ currentDateLabel }}</p>
          <p class="mt-1 text-sm font-semibold tabular-nums text-highlighted">
            {{ currentTimeLabel }}
          </p>
        </div>
      </div>
    </header>

    <div
      v-if="loading"
      class="dashboard-metrics"
      aria-label="Duke ngarkuar panelin"
      aria-busy="true"
    >
      <article v-for="i in 4" :key="i" class="dashboard-metric">
        <USkeleton class="h-24 w-full" />
      </article>
    </div>
    <template v-else-if="canSeeDashboard">
      <div
        class="dashboard-metrics"
        :class="{ 'dashboard-metrics-personal': !isReviewer }"
      >
        <NuxtLink
          v-for="stat in stats"
          :key="stat.label"
          :to="stat.to"
          class="dashboard-metric"
          :data-tone="stat.tone"
        >
          <div class="flex items-center justify-between gap-3">
            <span class="dashboard-metric-icon"
              ><UIcon :name="stat.icon" class="size-5"
            /></span>
            <UIcon name="i-lucide-arrow-up-right" class="size-4 text-dimmed" />
          </div>
          <span class="dashboard-metric-label">{{ stat.label }}</span>
          <strong class="dashboard-metric-value">{{ stat.amount }}</strong>
          <span class="text-xs text-muted">{{ stat.detail }}</span>
        </NuxtLink>
      </div>
      <section aria-labelledby="dashboard-shortcuts-title">
        <div class="mb-3 flex items-center gap-2">
          <UIcon name="i-lucide-zap" class="size-4 text-primary" />
          <h3
            id="dashboard-shortcuts-title"
            class="text-sm font-semibold text-highlighted"
          >
            Veprime të shpejta
          </h3>
        </div>
        <div class="dashboard-shortcuts">
          <NuxtLink
            v-for="item in shortcuts"
            :key="item.to"
            :to="item.to"
            class="dashboard-shortcut"
          >
            <span class="dashboard-shortcut-icon"
              ><UIcon :name="item.icon" class="size-5"
            /></span>
            <div class="min-w-0 flex-1">
              <h4 class="text-sm font-semibold text-highlighted">
                {{ item.title }}
              </h4>
              <p class="mt-1 text-xs leading-5 text-muted">
                {{ item.description }}
              </p>
            </div>
            <UIcon
              name="i-lucide-chevron-right"
              class="size-4 shrink-0 text-dimmed"
            />
          </NuxtLink>
        </div>
      </section>
      <div v-if="isReviewer" class="grid gap-5 xl:grid-cols-2">
        <UCard class="hr-card dashboard-activity" :ui="{ body: 'p-0 sm:p-0' }">
          <template #header>
            <div class="flex flex-wrap items-center justify-between gap-3">
              <div class="flex items-center gap-3">
                <span class="dashboard-shortcut-icon"
                  ><UIcon name="i-lucide-log-in" class="size-5"
                /></span>
                <div>
                  <h3 class="text-sm font-semibold text-highlighted">
                    Hyrjet sot
                  </h3>
                  <p class="mt-1 text-xs text-muted">
                    Regjistrimet e fundit të ekipit.
                  </p>
                </div>
              </div>
              <UButton
                to="/attendance"
                label="Shiko të gjitha"
                variant="link"
                size="sm"
                trailing-icon="i-lucide-arrow-right"
              />
            </div>
          </template>
          <div class="divide-y divide-default">
            <div
              v-for="entry in todayEntries"
              :key="entry.id"
              class="flex items-center justify-between gap-4 px-5 py-4 text-sm"
            >
              <HrPerson :name="entry.employee?.full_name || 'Pa emër'" />
              <span
                class="shrink-0 rounded-lg bg-success/10 px-2.5 py-1 text-xs font-medium tabular-nums text-success"
                >{{
                  entry.check_in
                    ? new Date(entry.check_in).toLocaleTimeString("en-US", {
                        hour: "2-digit",
                        minute: "2-digit",
                        hour12: true,
                      })
                    : "—"
                }}</span
              >
            </div>
            <HrEmptyState
              v-if="!todayEntries.length"
              title="Ende pa hyrje sot"
              description="Regjistrimet e ekipit do të shfaqen këtu."
              icon="i-lucide-clock-3"
            />
          </div>
        </UCard>
        <UCard class="hr-card dashboard-activity" :ui="{ body: 'p-0 sm:p-0' }">
          <template #header>
            <div class="flex flex-wrap items-center justify-between gap-3">
              <div class="flex items-center gap-3">
                <span class="dashboard-shortcut-icon"
                  ><UIcon name="i-lucide-calendar-clock" class="size-5"
                /></span>
                <div>
                  <h3 class="text-sm font-semibold text-highlighted">
                    Pushime në pritje
                  </h3>
                  <p class="mt-1 text-xs text-muted">
                    Kërkesat që presin shqyrtim.
                  </p>
                </div>
              </div>
              <UButton
                to="/leaves"
                label="Shqyrto kërkesat"
                variant="link"
                size="sm"
                trailing-icon="i-lucide-arrow-right"
              />
            </div>
          </template>
          <div class="divide-y divide-default">
            <div
              v-for="leave in pendingLeaves"
              :key="leave.id"
              class="flex flex-wrap items-center justify-between gap-3 px-5 py-4 text-sm"
            >
              <HrPerson :name="leave.employee?.full_name || 'Pa emër'" />
              <span class="text-xs tabular-nums text-muted"
                >{{ leave.start_date }} – {{ leave.end_date }}</span
              >
            </div>
            <HrEmptyState
              v-if="!pendingLeaves.length"
              title="Asnjë kërkesë në pritje"
              description="Kërkesat e reja për pushim do të shfaqen këtu."
              icon="i-lucide-calendar-check"
            />
          </div>
        </UCard>
      </div>
      <div v-else class="dashboard-workday-note">
        <span
          class="flex size-10 shrink-0 items-center justify-center rounded-xl bg-success/10 text-success"
          ><UIcon name="i-lucide-circle-check" class="size-5"
        /></span>
        <div class="flex-1">
          <h3 class="text-sm font-semibold text-highlighted">
            Hyrja u regjistrua
          </h3>
          <p class="mt-1 text-xs leading-5 text-muted">
            Në fund të orarit, dorëzo raportin ditor dhe regjistro daljen.
          </p>
        </div>
        <UButton
          to="/attendance"
          label="Hyrje / Dalje"
          variant="outline"
          color="neutral"
          trailing-icon="i-lucide-arrow-right"
        />
      </div>
    </template>
    <div v-else class="dashboard-start" data-testid="dashboard-checkin-gate">
      <div class="dashboard-start-main">
        <span class="dashboard-start-icon"
          ><UIcon name="i-lucide-fingerprint" class="size-8"
        /></span>
        <span class="dashboard-status"
          ><span class="size-1.5 rounded-full bg-warning" />Hyrja ende nuk është
          regjistruar</span
        >
        <h3>Gati për një ditë të re pune?</h3>
        <p>
          Regjistro hyrjen në punë për të hapur përmbledhjen tënde ditore. Pas
          hyrjes, këtu do të gjesh raportet dhe kërkesat e tua.
        </p>
        <UButton
          to="/attendance"
          label="Shko te Hyrje / Dalje"
          size="lg"
          trailing-icon="i-lucide-arrow-right"
        />
        <span class="text-xs text-muted"
          >Regjistrimi kryhet te faqja Hyrje / Dalje.</span
        >
      </div>
      <aside
        class="dashboard-start-guide"
        aria-labelledby="workday-guide-title"
      >
        <p class="hr-eyebrow">Rrjedha e ditës</p>
        <h3 id="workday-guide-title">Tri hapa të thjeshtë</h3>
        <ol class="dashboard-steps">
          <li>
            <span>01</span>
            <div>
              <h4>Regjistro hyrjen</h4>
              <p>Shëno fillimin e ditës së punës.</p>
            </div>
          </li>
          <li>
            <span>02</span>
            <div>
              <h4>Plotëso raportin ditor</h4>
              <p>Përmblidh punën, rezultatet dhe planin për nesër.</p>
            </div>
          </li>
          <li>
            <span>03</span>
            <div>
              <h4>Regjistro daljen</h4>
              <p>Përfundo regjistrimin në mbyllje të orarit.</p>
            </div>
          </li>
        </ol>
      </aside>
    </div>
  </section>
</template>

<style scoped>
.dashboard-hero {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 24px;
  padding: 24px;
  border: 1px solid var(--border);
  border-radius: 18px;
  background: linear-gradient(115deg, var(--surface) 55%, var(--primary-soft));
}
.dashboard-hero h2 {
  margin: 0;
  font-size: 28px;
  font-weight: 650;
  letter-spacing: -0.04em;
  line-height: 1.2;
  text-align: left;
}
.dashboard-hero-icon,
.dashboard-shortcut-icon {
  display: grid;
  place-items: center;
  flex-shrink: 0;
  border: 1px solid color-mix(in srgb, var(--ui-primary) 15%, transparent);
  border-radius: 13px;
  background: var(--primary-soft);
  color: var(--ui-primary);
}
.dashboard-hero-icon {
  width: 52px;
  height: 52px;
  background: var(--surface);
}
.dashboard-clock {
  display: flex;
  align-items: center;
  flex-shrink: 0;
  gap: 12px;
  padding: 12px 16px;
  border: 1px solid var(--border);
  border-radius: 12px;
  background: var(--surface);
}
.dashboard-metrics {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 16px;
}
.dashboard-metrics-personal {
  grid-template-columns: repeat(3, minmax(0, 1fr));
}
.dashboard-metric {
  display: flex;
  min-width: 0;
  flex-direction: column;
  align-items: flex-start;
  padding: 20px;
  border: 1px solid var(--border);
  border-radius: 16px;
  background: var(--surface);
  box-shadow: 0 3px 12px rgb(23 32 51 / 2%);
  transition:
    border-color 0.15s ease,
    box-shadow 0.15s ease;
}
.dashboard-metric > div {
  width: 100%;
}
.dashboard-metric:hover,
.dashboard-shortcut:hover {
  border-color: color-mix(in srgb, var(--ui-primary) 35%, var(--border));
  box-shadow: 0 6px 18px rgb(23 32 51 / 5%);
}
.dashboard-metric-icon {
  display: grid;
  place-items: center;
  width: 40px;
  height: 40px;
  border-radius: 12px;
  background: var(--primary-soft);
  color: var(--ui-primary);
}
[data-tone="amber"] .dashboard-metric-icon {
  color: var(--ui-warning);
  background: color-mix(in srgb, var(--ui-warning) 12%, transparent);
}
[data-tone="green"] .dashboard-metric-icon {
  color: var(--ui-success);
  background: color-mix(in srgb, var(--ui-success) 12%, transparent);
}
[data-tone="violet"] .dashboard-metric-icon {
  color: light-dark(#7c3aed, #c4b5fd);
  background: light-dark(#f3edff, #30224c);
}
.dashboard-metric-label {
  margin-top: 16px;
  color: var(--muted);
  font-size: 12px;
}
.dashboard-metric-value {
  margin-block: 6px 8px;
  font-size: clamp(23px, 2vw, 30px);
  font-weight: 650;
  line-height: 1.25;
  letter-spacing: -0.035em;
  overflow-wrap: anywhere;
  font-variant-numeric: tabular-nums;
}
.dashboard-shortcuts {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 16px;
}
.dashboard-shortcut {
  display: flex;
  align-items: center;
  gap: 14px;
  padding: 18px;
  border: 1px solid var(--border);
  border-radius: 14px;
  background: var(--surface);
  transition:
    border-color 0.15s ease,
    box-shadow 0.15s ease;
}
.dashboard-shortcut-icon {
  width: 40px;
  height: 40px;
  border-radius: 11px;
}
.dashboard-workday-note {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 16px;
  padding: 20px;
  border: 1px solid var(--border);
  border-radius: 16px;
  background: var(--surface);
}
.dashboard-start {
  display: grid;
  grid-template-columns: minmax(0, 1.4fr) minmax(0, 1fr);
  overflow: hidden;
  border: 1px solid var(--border);
  border-radius: 20px;
  background: var(--surface);
  box-shadow: 0 4px 20px rgb(23 32 51 / 3%);
}
.dashboard-start-main {
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  gap: 18px;
  padding: clamp(24px, 3vw, 48px);
}
.dashboard-start-icon {
  display: grid;
  place-items: center;
  width: 64px;
  height: 64px;
  border: 1px solid color-mix(in srgb, var(--ui-primary) 18%, transparent);
  border-radius: 20px;
  background: var(--primary-soft);
  color: var(--ui-primary);
}
.dashboard-status {
  display: flex;
  align-items: center;
  gap: 7px;
  color: var(--muted);
  font-size: 12px;
}
.dashboard-start-main h3 {
  margin: 0;
  font-size: clamp(23px, 2vw, 30px);
  font-weight: 650;
  line-height: 1.25;
  letter-spacing: -0.035em;
}
.dashboard-start-main > p {
  max-width: 55ch;
  color: var(--muted);
  font-size: 14px;
  line-height: 1.8;
}
.dashboard-start-guide {
  align-self: stretch;
  display: flex;
  flex-direction: column;
  justify-content: center;
  padding: clamp(24px, 3vw, 48px);
  border-left: 1px solid var(--border);
  background: color-mix(in srgb, var(--background) 65%, var(--surface));
}
.dashboard-start-guide > h3 {
  margin-top: 3px;
  font-size: 18px;
  font-weight: 600;
  letter-spacing: -0.025em;
}
.dashboard-steps {
  display: grid;
  gap: 26px;
  margin-top: 28px;
}
.dashboard-steps li {
  display: flex;
  gap: 14px;
  align-items: flex-start;
}
.dashboard-steps li > span {
  display: grid;
  place-items: center;
  flex-shrink: 0;
  width: 34px;
  height: 34px;
  border: 1px solid var(--border);
  border-radius: 11px;
  background: var(--surface);
  color: var(--ui-primary);
  font-size: 11px;
  font-weight: 650;
}
.dashboard-steps h4 {
  font-size: 13px;
  font-weight: 600;
}
.dashboard-steps p {
  margin-top: 5px;
  color: var(--muted);
  font-size: 12px;
  line-height: 1.6;
}
.dashboard-metric:focus-visible,
.dashboard-shortcut:focus-visible {
  outline: 2px solid var(--ui-primary);
  outline-offset: 4px;
}
@media (max-width: 1100px) {
  .dashboard-metrics {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
  .dashboard-shortcuts {
    grid-template-columns: 1fr;
  }
}
@media (max-width: 767px) {
  .dashboard-hero {
    flex-direction: column;
    align-items: stretch;
    gap: 20px;
    padding: 20px;
  }
  .dashboard-clock {
    align-self: flex-start;
    padding: 8px 12px;
  }
  .dashboard-start {
    grid-template-columns: 1fr;
  }
  .dashboard-start-guide {
    border-left: 0;
    border-top: 1px solid var(--border);
  }
}
@media (max-width: 640px) {
  .dashboard-workday-note > div {
    flex-basis: 200px;
  }
  .dashboard-workday-note > a {
    width: 100%;
    justify-content: center;
  }
  .dashboard-hero h2 {
    font-size: 24px;
  }
  .dashboard-hero-icon {
    width: 42px;
    height: 42px;
  }
  .dashboard-metrics {
    gap: 10px;
  }
  .dashboard-metric {
    padding: 14px;
  }
  .dashboard-metric-value {
    font-size: 23px;
  }
  .dashboard-metrics-personal > :last-child {
    grid-column: 1 / -1;
  }
  .dashboard-shortcut {
    padding: 16px;
  }
}
@media (prefers-reduced-motion: reduce) {
  .dashboard-metric,
  .dashboard-shortcut {
    transition: none;
  }
}
</style>
