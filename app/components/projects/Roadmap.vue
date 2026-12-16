<script setup lang="ts">
import { analyzePlan } from "~~/shared/utils/forecast";
import { formatDateSq, formatDateTimeSq } from "~~/shared/utils/okr";
import {
  baselineDrift,
  roadmapOutlook,
  type MilestoneStatus,
} from "~~/shared/utils/roadmap";
import type { Milestone, RoadmapData } from "~/types/roadmap";

const props = defineProps<{ projectId: string }>();
const data = ref<RoadmapData | null>(null);
const failed = ref(false);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);

async function load() {
  failed.value = false;
  try {
    data.value = await $fetch<RoadmapData>(
      `/api/projects/${props.projectId}/roadmap`,
    );
  } catch (error) {
    failed.value = true;
    errorMessage.value = apiErrorMessage(error, "Roadmap-i nuk u ngarkua.");
  }
}
onMounted(load);
async function saved(message: string) {
  errorMessage.value = "";
  successMessage.value = "";
  await load();
  if (!failed.value) successMessage.value = message;
}

const baseline = computed(() => data.value?.baselines[0] || null);
const outlook = computed(() =>
  roadmapOutlook(data.value?.milestones || [], data.value?.today || ""),
);
const plan = computed(() =>
  analyzePlan(data.value?.milestones || [], data.value?.today || ""),
);
const critical = computed(() => new Set(plan.value?.critical || []));
const rows = computed(() =>
  (data.value?.milestones || []).map((m) => ({
    m,
    outlook: outlook.value.get(m.id)!,
    drift:
      baseline.value && m.status !== "cancelled"
        ? baselineDrift(m, baseline.value.snapshot)
        : null,
    approvedDate:
      baseline.value?.snapshot.find((s) => s.id === m.id)?.planned_date || null,
  })),
);
type Row = (typeof rows.value)[number];
const steps = computed(() =>
  rows.value.filter((r) => r.m.status !== "cancelled"),
);
const done = computed(
  () => steps.value.filter((r) => r.m.status === "completed").length,
);
/** The first step not yet reached: what the team is working towards. */
const current = computed(() =>
  steps.value.find((r) => r.m.status !== "completed"),
);
// The current step starts open; everything else opens on request.
const openId = ref<string | null>(null);
watch(current, (row) => {
  if (openId.value === null && row) openId.value = row.m.id;
});

function stateOf(r: Row) {
  if (r.m.status === "completed")
    return {
      icon: "i-lucide-check",
      node: "bg-success text-inverted",
      bar: "bg-success",
      text: "text-success",
    };
  if (r.m.status === "cancelled")
    return {
      icon: "i-lucide-x",
      node: "bg-elevated text-muted",
      bar: "bg-elevated",
      text: "text-muted",
    };
  if (r.outlook.overdue)
    return {
      icon: "i-lucide-triangle-alert",
      node: "bg-error text-inverted",
      bar: "bg-error",
      text: "text-error",
    };
  if (r.outlook.blockedBy.length)
    return {
      icon: "i-lucide-clock",
      node: "bg-warning text-inverted",
      bar: "bg-warning/60",
      text: "text-warning",
    };
  return {
    icon:
      r.m.status === "in_progress" ? "i-lucide-play" : "i-lucide-circle-dashed",
    node:
      r.m.status === "in_progress"
        ? "bg-primary text-inverted"
        : "bg-elevated text-muted",
    bar: r.m.status === "in_progress" ? "bg-primary" : "bg-accented",
    text: "text-muted",
  };
}

/** One plain sentence per step. */
function summaryOf(r: Row): string {
  if (r.m.status === "completed")
    return `U arrit më ${formatDateSq(r.m.actual_date)}`;
  if (r.m.status === "cancelled") return "I anuluar";
  if (!r.m.planned_date) return "Pa datë";
  if (r.outlook.overdue)
    return `${r.outlook.slipDays} ditë me vonesë · afati ishte ${formatDateSq(r.m.planned_date)}`;
  if (r.outlook.blockedBy.length && r.outlook.notBefore)
    return `Mund të shtyhet te ${formatDateSq(r.outlook.notBefore)}, për shkak të hapit para tij`;
  return `Afati ${formatDateSq(r.m.planned_date)}`;
}

const titleOf = (id: string) =>
  data.value?.milestones.find((m) => m.id === id)?.title || "—";

const modalOpen = ref(false);
const editing = ref<Milestone | null>(null);
function openModal(milestone: Milestone | null) {
  editing.value = milestone;
  modalOpen.value = true;
}

const reason = reactive({
  open: false,
  title: "",
  description: "",
  confirmLabel: "",
  confirmColor: "primary" as "primary" | "error" | "success",
  required: false,
  label: "Arsyeja",
  submit: async (_: string) => {},
});
function setStatus(m: Milestone, status: MilestoneStatus, label: string) {
  const reopen = ["completed", "cancelled"].includes(m.status);
  Object.assign(reason, {
    open: true,
    title: `${label}: ${m.title}`,
    description: "Ndryshimi ruhet në historinë e projektit.",
    confirmLabel: label,
    confirmColor: status === "cancelled" ? "error" : "primary",
    required: status === "completed" || status === "cancelled" || reopen,
    label: status === "completed" ? "Evidenca" : "Arsyeja",
    submit: async (note: string) => {
      await $fetch(
        `/api/projects/${props.projectId}/milestones/${m.id}/status`,
        { method: "PATCH", body: { status, note, revision: m.revision } },
      );
      await saved("Statusi i milestone u përditësua.");
    },
  });
}
function approve() {
  const next = (baseline.value?.version || 0) + 1;
  Object.assign(reason, {
    open: true,
    title: `Aprovo roadmap-in (versioni ${next})`,
    description:
      "Datat aktuale ruhen si plan i aprovuar. Versionet e vjetra nuk ndryshohen.",
    confirmLabel: "Aprovo",
    confirmColor: "success",
    required: next > 1,
    label: "Arsyeja",
    submit: async (text: string) => {
      await $fetch(`/api/projects/${props.projectId}/baselines`, {
        method: "POST",
        body: { reason: text },
      });
      await saved("Roadmap-i u aprovua.");
    },
  });
}

const canProgress = (m: Milestone) =>
  data.value?.canManage || m.owner_id === data.value?.actorId;
function actions(m: Milestone) {
  const list: { status: MilestoneStatus; label: string }[] = [];
  if (!canProgress(m)) return list;
  if (m.status === "planned")
    list.push({ status: "in_progress", label: "Fillo" });
  if (m.status === "planned" || m.status === "in_progress")
    list.push({ status: "completed", label: "Arritur" });
  if (data.value?.canManage) {
    if (m.status === "planned" || m.status === "in_progress")
      list.push({ status: "cancelled", label: "Anulo" });
    if (m.status === "completed")
      list.push({ status: "in_progress", label: "Rihap" });
    if (m.status === "cancelled")
      list.push({ status: "planned", label: "Rikthe" });
  }
  return list;
}
const driftText = (days: number) =>
  `${days > 0 ? "+" : ""}${days} ditë nga plani i aprovuar`;
</script>

<template>
  <UCard class="hr-card">
    <template #header>
      <div class="flex flex-wrap items-center justify-between gap-3">
        <h2 class="font-semibold text-highlighted">Roadmap</h2>
        <div v-if="data?.canManage" class="flex gap-2">
          <UButton
            v-if="data.milestones.length"
            size="sm"
            variant="outline"
            color="success"
            icon="i-lucide-badge-check"
            label="Aprovo planin"
            @click="approve"
          />
          <UButton
            size="sm"
            icon="i-lucide-plus"
            label="Milestone"
            @click="openModal(null)"
          />
        </div>
      </div>
    </template>

    <div v-if="failed" class="space-y-2 text-sm">
      <p class="text-muted">Roadmap-i nuk u ngarkua.</p>
      <UButton
        size="sm"
        variant="outline"
        label="Provo përsëri"
        @click="load"
      />
    </div>
    <USkeleton v-else-if="!data" class="h-48 w-full" />
    <p v-else-if="!data.milestones.length" class="text-sm text-muted">
      Ende pa milestones.
    </p>
    <div v-else class="space-y-6">
      <!-- Three answers before any detail. -->
      <dl class="grid gap-3 sm:grid-cols-3">
        <div class="rounded-xl bg-elevated/50 p-4">
          <dt class="text-xs text-muted">Të arritura</dt>
          <dd class="mt-1 text-xl font-semibold text-highlighted">
            {{ done }} nga {{ steps.length }}
          </dd>
          <dd class="mt-2 flex gap-1" aria-hidden="true">
            <span
              v-for="r in steps"
              :key="r.m.id"
              class="h-1.5 flex-1 rounded-full"
              :class="stateOf(r).bar"
            />
          </dd>
        </div>
        <div class="rounded-xl bg-elevated/50 p-4">
          <dt class="text-xs text-muted">Hapi tani</dt>
          <dd class="mt-1 font-semibold leading-snug text-highlighted">
            {{ current?.m.title || "Të gjitha u arritën" }}
          </dd>
          <dd
            v-if="current"
            class="mt-1 text-xs"
            :class="stateOf(current).text"
          >
            {{ summaryOf(current) }}
          </dd>
        </div>
        <div class="rounded-xl bg-elevated/50 p-4">
          <dt class="text-xs text-muted">Përfundimi i pritur</dt>
          <dd class="mt-1 text-xl font-semibold text-highlighted">
            {{ plan ? formatDateSq(plan.forecastEnd) : "—" }}
          </dd>
          <dd
            v-if="plan"
            class="mt-1 text-xs"
            :class="plan.slipDays ? 'text-error' : 'text-success'"
          >
            {{
              plan.slipDays
                ? `${plan.slipDays} ditë më vonë se plani`
                : "Sipas planit"
            }}
          </dd>
        </div>
      </dl>

      <ol>
        <li v-for="(r, i) in rows" :key="r.m.id" class="relative flex gap-4">
          <!-- The line that joins one step to the next. -->
          <span
            v-if="i < rows.length - 1"
            class="absolute bottom-0 left-4 top-9 w-0.5 -translate-x-1/2"
            :class="
              r.m.status === 'completed' ? 'bg-success/50' : 'bg-elevated'
            "
            aria-hidden="true"
          />
          <span
            class="z-10 mt-1 grid size-8 shrink-0 place-items-center rounded-full"
            :class="stateOf(r).node"
          >
            <UIcon :name="stateOf(r).icon" class="size-4" />
          </span>

          <div class="min-w-0 flex-1 pb-4">
            <button
              type="button"
              class="flex w-full items-center gap-3 rounded-xl px-3 py-2 text-left transition-colors hover:bg-elevated/60"
              :class="{
                'bg-elevated/50': openId === r.m.id,
                'opacity-60': r.m.status === 'cancelled',
              }"
              :aria-expanded="openId === r.m.id"
              @click="openId = openId === r.m.id ? '' : r.m.id"
            >
              <span class="min-w-0 flex-1">
                <span class="block font-medium text-highlighted">{{
                  r.m.title
                }}</span>
                <span class="block text-sm" :class="stateOf(r).text">{{
                  summaryOf(r)
                }}</span>
              </span>
              <UIcon
                name="i-lucide-chevron-down"
                class="size-4 shrink-0 text-muted transition-transform"
                :class="{ 'rotate-180': openId === r.m.id }"
              />
            </button>

            <div v-if="openId === r.m.id" class="space-y-2 px-3 pt-3 text-sm">
              <p v-if="r.m.status_note">{{ r.m.status_note }}</p>
              <ul class="space-y-1 text-muted">
                <li v-if="r.m.owner_id">
                  Përgjegjës: {{ data.people[r.m.owner_id] }}
                </li>
                <li v-if="r.m.planned_date">
                  Plani: {{ formatDateSq(r.m.planned_date) }}
                </li>
                <li v-if="r.m.dependsOn.length">
                  Fillon pas: {{ r.m.dependsOn.map(titleOf).join(", ") }}
                </li>
                <li v-if="critical.has(r.m.id)" class="text-warning">
                  Nëse ky hap vonohet, vonohet gjithë projekti.
                </li>
                <li v-if="r.drift === 'new'">Shtuar pas aprovimit të planit</li>
                <li v-else-if="r.drift">{{ driftText(r.drift) }}</li>
              </ul>
              <div class="flex flex-wrap gap-1 pt-1">
                <UButton
                  v-for="a in actions(r.m)"
                  :key="a.status"
                  size="xs"
                  :variant="a.status === 'cancelled' ? 'ghost' : 'outline'"
                  :color="a.status === 'cancelled' ? 'error' : 'primary'"
                  :label="a.label"
                  @click="setStatus(r.m, a.status, a.label)"
                />
                <UButton
                  v-if="data.canManage"
                  size="xs"
                  variant="ghost"
                  color="neutral"
                  icon="i-lucide-pencil"
                  label="Edito"
                  @click="openModal(r.m)"
                />
              </div>
            </div>
          </div>
        </li>
      </ol>

      <details class="text-sm">
        <summary class="cursor-pointer text-muted">
          Parashikimi dhe "po sikur vonohet diçka?"
        </summary>
        <div class="mt-3">
          <ProjectsForecast :data="data" />
        </div>
      </details>

      <details v-if="data.baselines.length" class="text-sm">
        <summary class="cursor-pointer text-muted">
          Versionet e aprovuara ({{ data.baselines.length }})
        </summary>
        <ul class="mt-2 space-y-2">
          <li v-for="b in data.baselines" :key="b.id">
            <p>
              <strong>Versioni {{ b.version }}</strong> —
              {{ b.approved_by_name }}, {{ formatDateTimeSq(b.approved_at) }}
              <template v-if="b.reason"> · {{ b.reason }}</template>
            </p>
            <p class="text-xs text-muted">
              {{
                b.snapshot
                  .map((s) => `${s.title}: ${formatDateSq(s.planned_date)}`)
                  .join(" · ")
              }}
            </p>
          </li>
        </ul>
      </details>
    </div>

    <ProjectsMilestoneModal
      v-if="data"
      v-model:open="modalOpen"
      :project-id="projectId"
      :data="data"
      :milestone="editing"
      @saved="saved('Milestone u ruajt.')"
    />
    <StrategyReasonModal
      v-model:open="reason.open"
      :title="reason.title"
      :description="reason.description"
      :confirm-label="reason.confirmLabel"
      :confirm-color="reason.confirmColor"
      :reason-required="reason.required"
      :reason-label="reason.label"
      :submit="reason.submit"
    />
  </UCard>
</template>
