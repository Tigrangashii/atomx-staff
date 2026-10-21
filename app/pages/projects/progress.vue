<script setup lang="ts">
import {
  currentProgressMonth,
  isProgressMonth,
  isProgressPercentage,
  progressMonthLabel,
  projectProgressSeries,
  type ProjectProgressResponse,
  type MonthlyProgressEntry,
} from "~~/shared/utils/project-progress";
import ProjectsProgressChart from "~/components/projects/ProgressChart.vue";
import { formatReportSubmission } from "~~/shared/utils/report-submission";

// A sibling route avoids mounting the material Workspace as a parent page.
definePageMeta({
  path: "/projects/:id/progress",
  middleware: ["auth", "permissions"],
});
const route = useRoute();
const projectId = computed(() => String(route.params.id));
const result = ref<ProjectProgressResponse | null>(null);
const loading = ref(true);
const saving = ref(false);
const error = ref("");
const formError = ref("");
const success = ref("");
const modalOpen = ref(false);
const maxMonth = currentProgressMonth();
const form = reactive({ month: maxMonth, percentage: "" });
const expectedRevision = ref(0);
const canWrite = computed(() => result.value?.canWrite === true);
const rows = computed(() =>
  Object.entries(result.value?.monthlyProgress || {})
    .map(([month, entry]) => ({ month, ...entry }))
    .sort((a, b) => b.month.localeCompare(a.month)),
);
const selectedYear = ref(maxMonth.slice(0, 4));
const selectedMonth = ref(maxMonth);
const currentEntry = computed(() => result.value?.monthlyProgress[maxMonth]);
const selectedEntry = computed(
  () => result.value?.monthlyProgress[selectedMonth.value],
);
const years = computed(() =>
  [
    ...new Set([
      maxMonth.slice(0, 4),
      ...rows.value.map((row) => row.month.slice(0, 4)),
    ]),
  ]
    .sort()
    .reverse(),
);
const series = computed(() =>
  projectProgressSeries(
    result.value?.monthlyProgress || {},
    selectedYear.value,
  ),
);
const monthItems = computed(() =>
  series.value.map((item) => ({
    label: progressMonthLabel(item.month),
    value: item.month,
  })),
);
const reportedMonths = computed(
  () => series.value.filter((item) => item.percentage !== null).length,
);
const ringLength = 2 * Math.PI * 52;
watch(
  selectedYear,
  (year) => {
    selectedMonth.value =
      year === maxMonth.slice(0, 4)
        ? maxMonth
        : rows.value.find((row) => row.month.startsWith(`${year}-`))?.month ||
          `${year}-01`;
  },
  { flush: "sync" },
);
const existingMonth = computed(() => result.value?.monthlyProgress[form.month]);
let version = 0;
let ready = false;

async function load() {
  const request = ++version;
  const id = projectId.value;
  loading.value = true;
  ready = false;
  error.value = "";
  try {
    const data = await $fetch<ProjectProgressResponse>(
      `/api/projects/${id}/progress`,
    );
    if (request !== version) return;
    result.value = data;
    ready = true;
  } catch (e: any) {
    if (request === version)
      error.value =
        e.data?.message ||
        e.message ||
        "Progresi nuk u ngarkua. Provo përsëri.";
  } finally {
    if (request === version) loading.value = false;
  }
}
function populateMonth() {
  const entry = existingMonth.value;
  form.percentage = entry ? String(entry.percentage) : "";
  expectedRevision.value = entry?.revision ?? 0;
}
watch(() => form.month, populateMonth);
function openReport(month = maxMonth) {
  if (!canWrite.value || !ready || loading.value || saving.value) return;
  form.month = month;
  populateMonth();
  formError.value = "";
  success.value = "";
  modalOpen.value = true;
}
async function save() {
  if (saving.value || !canWrite.value || !ready) return;
  if (
    !isProgressMonth(form.month) ||
    form.month > maxMonth ||
    form.percentage === "" ||
    !isProgressPercentage(Number(form.percentage))
  ) {
    formError.value =
      "Zgjidh muajin dhe shëno përqindjen 0–100, me deri dy shifra pas presjes.";
    return;
  }
  const id = projectId.value;
  const month = form.month;
  saving.value = true;
  formError.value = "";
  try {
    const entry = await $fetch<MonthlyProgressEntry>(
      `/api/projects/${id}/progress`,
      {
        method: "PATCH",
        body: {
          month,
          percentage: Number(form.percentage),
          expectedRevision: expectedRevision.value,
        },
      },
    );
    if (id !== projectId.value || !result.value) return;
    // Merge just the saved month locally; do not re-fetch unrelated project data.
    result.value.monthlyProgress = {
      ...result.value.monthlyProgress,
      [month]: entry,
    };
    selectedYear.value = month.slice(0, 4);
    selectedMonth.value = month;
    modalOpen.value = false;
    success.value = `Progresi për ${progressMonthLabel(month)} u ruajt.`;
  } catch (e: any) {
    if (id !== projectId.value) return;
    if ((e.statusCode || e.status) === 409) {
      // Never silently re-submit against a newer version. Show it for review.
      await load();
      populateMonth();
      formError.value =
        "Ky muaj është ndryshuar ndërkohë. Kontrollo vlerën e rifreskuar para se ta ruash përsëri.";
    } else {
      formError.value =
        e.data?.message || e.message || "Raportimi nuk u ruajt.";
    }
  } finally {
    saving.value = false;
  }
}
watch(projectId, () => {
  modalOpen.value = false;
  result.value = null;
  success.value = "";
  selectedYear.value = maxMonth.slice(0, 4);
  selectedMonth.value = maxMonth;
  void load();
});
onMounted(load);
onBeforeUnmount(() => {
  ++version;
});
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Progresi mujor"
      :description="result?.project.name || 'Raportimet mujore të projektit.'"
      icon="i-lucide-chart-no-axes-combined"
    >
      <UButton
        to="/projects"
        label="Projektet"
        icon="i-lucide-arrow-left"
        color="neutral"
        variant="outline"
      />
      <UButton
        v-if="canWrite"
        label="Raporto progresin"
        icon="i-lucide-plus"
        :disabled="loading || saving || !ready"
        @click="openReport()"
      />
      <UButton
        label="Rifresko"
        icon="i-lucide-refresh-cw"
        color="neutral"
        variant="ghost"
        :loading="loading"
        :disabled="saving"
        @click="load"
      />
    </HrPageHeader>
    <UAlert v-if="error" color="error" :description="error" />
    <UAlert v-if="success" color="success" :description="success" />
    <template v-if="!error">
      <UCard class="hr-card">
        <div v-if="loading" class="flex items-center gap-6">
          <USkeleton class="size-36 rounded-full" /><USkeleton
            class="h-20 flex-1"
          />
        </div>
        <div v-else class="current-month-panel">
          <div
            class="current-month-ring"
            :role="currentEntry ? 'progressbar' : 'img'"
            :aria-label="`Progresi për ${progressMonthLabel(maxMonth)}`"
            :aria-valuenow="currentEntry?.percentage"
            :aria-valuemin="currentEntry ? 0 : undefined"
            :aria-valuemax="currentEntry ? 100 : undefined"
          >
            <svg viewBox="0 0 128 128" aria-hidden="true">
              <circle cx="64" cy="64" r="52" class="ring-track" />
              <circle
                cx="64"
                cy="64"
                r="52"
                class="ring-value"
                :stroke-dasharray="ringLength"
                :stroke-dashoffset="
                  ringLength * (1 - (currentEntry?.percentage ?? 0) / 100)
                "
              />
            </svg>
            <div class="current-month-number">
              <strong data-testid="current-month-value">{{
                currentEntry ? `${currentEntry.percentage}%` : "—"
              }}</strong
              ><span>{{ currentEntry ? "progres mujor" : "pa raportim" }}</span>
            </div>
          </div>
          <div class="min-w-0 flex-1">
            <p class="text-xs font-medium uppercase tracking-wider text-muted">
              Muaji aktual
            </p>
            <h3 class="mt-1 text-2xl font-semibold text-highlighted">
              {{ progressMonthLabel(maxMonth) }}
            </h3>
            <p class="mt-2 text-sm text-muted">
              {{
                currentEntry
                  ? "Progresi i raportuar vetëm për këtë muaj."
                  : "HR ende nuk ka regjistruar progresin për këtë muaj."
              }}
            </p>
            <p v-if="currentEntry" class="mt-2 text-xs text-muted">
              {{ currentEntry.reported_name || "HR" }} ·
              {{ formatReportSubmission(currentEntry.reported_at) }}
            </p>
          </div>
          <UButton
            v-if="canWrite"
            :label="currentEntry ? 'Përditëso këtë muaj' : 'Raporto këtë muaj'"
            icon="i-lucide-pencil-line"
            variant="soft"
            :disabled="saving"
            @click="openReport(maxMonth)"
          />
        </div>
      </UCard>
      <UCard class="hr-card">
        <template #header>
          <div class="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h3 class="font-semibold text-highlighted">
                Ecuria sipas muajve
              </h3>
              <p class="mt-1 text-xs text-muted">
                {{ reportedMonths }} muaj të raportuar gjatë vitit
                {{ selectedYear }}
              </p>
            </div>
            <USelect
              v-model="selectedYear"
              :items="years"
              aria-label="Viti i grafikut"
              class="w-28"
              :disabled="loading || saving"
            />
          </div>
        </template>
        <USkeleton v-if="loading" class="h-64 w-full" />
        <template v-else>
          <ProjectsProgressChart
            :series="series"
            :selected-month="selectedMonth"
            @select="selectedMonth = $event"
          />
          <div
            class="mt-5 flex items-start gap-2 rounded-xl bg-elevated/50 p-3 text-xs leading-relaxed text-muted"
          >
            <UIcon name="i-lucide-info" class="mt-0.5 size-4 shrink-0" />
            <p>
              Çdo pikë tregon progresin vetëm të atij muaji, jo progresin total
              të projektit. Përqindjet nuk mblidhen mes muajve.
            </p>
          </div>
          
        </template>
      </UCard>
    </template>
    <UModal
      v-model:open="modalOpen"
      title="Raporto progresin mujor"
      :dismissible="!saving"
      :close="saving ? false : undefined"
      :description="result?.project.name"
    >
      <template #body>
        <form class="space-y-4" @submit.prevent="save">
          <UAlert v-if="formError" color="error" :description="formError" />
          <UFormField label="Muaji dhe viti" required
            ><UInput
              v-model="form.month"
              type="month"
              min="0001-01"
              :max="maxMonth"
              required
              :disabled="saving"
              class="w-full"
          /></UFormField>
          <UFormField label="Progresi i muajit (%)" required
            ><UInput
              v-model="form.percentage"
              type="number"
              :min="0"
              :max="100"
              :step="0.01"
              placeholder="p.sh. 65"
              required
              :disabled="saving"
              class="w-full"
          /></UFormField>
          <p v-if="existingMonth" class="text-xs text-muted">
            Ky muaj është raportuar me {{ existingMonth.percentage }}%.
            Ndryshimi ruhet në historik.
          </p>
          <div class="flex justify-end gap-2 pt-2">
            <UButton
              label="Anulo"
              color="neutral"
              variant="ghost"
              :disabled="saving"
              @click="modalOpen = false"
            /><UButton
              type="submit"
              label="Ruaj progresin"
              :loading="saving"
              :disabled="loading || !ready"
            />
          </div>
        </form>
      </template>
    </UModal>
  </section>
</template>

<style scoped>
.current-month-panel {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 24px;
}
.current-month-ring {
  position: relative;
  width: 144px;
  height: 144px;
  flex-shrink: 0;
}
.current-month-ring svg {
  display: block;
  width: 100%;
  height: 100%;
  transform: rotate(-90deg);
}
.ring-track,
.ring-value {
  fill: none;
  stroke-width: 9;
}
.ring-track {
  stroke: var(--border);
}
.ring-value {
  stroke: var(--ui-primary);
  stroke-linecap: round;
}
.current-month-number {
  position: absolute;
  inset: 0;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 2px;
}
.current-month-number strong {
  font-size: 30px;
  line-height: 1.2;
  font-weight: 650;
  letter-spacing: -0.04em;
  color: var(--text);
  font-variant-numeric: tabular-nums;
}
.current-month-number span {
  font-size: 10px;
  color: var(--muted);
}
.selected-month-panel {
  margin-top: 20px;
  padding: 16px;
  border: 1px solid var(--border);
  border-radius: 12px;
}
@media (max-width: 640px) {
  .current-month-panel {
    gap: 16px;
  }
  .current-month-ring {
    width: 112px;
    height: 112px;
  }
  .current-month-panel > :last-child:not(.flex-1) {
    width: 100%;
    justify-content: center;
  }
  .current-month-number strong {
    font-size: 25px;
  }
}
</style>
