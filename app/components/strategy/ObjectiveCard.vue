<script setup lang="ts">
import {
  formatDateSq,
  formatMetric,
  formatPercent,
  HEALTH_LABELS,
  KR_DIRECTIONS,
  MEASUREMENT_STATUSES,
  OBJECTIVE_LEVELS,
  OBJECTIVE_STATUSES,
  type Health,
  type Measurement,
  type ObjectiveStatus,
} from "~~/shared/utils/okr";
import type {
  KeyResultView,
  ObjectiveView,
  StrategyOverview,
} from "~/types/strategy";

const props = defineProps<{
  objective: ObjectiveView;
  overview: StrategyOverview;
  parentTitle: string | null;
}>();
const emit = defineEmits<{
  edit: [];
  status: [status: "active" | "closed" | "cancelled"];
  history: [];
  dependencies: [];
  addKr: [];
  editKr: [kr: KeyResultView];
  measure: [kr: KeyResultView];
  verify: [m: Measurement];
  reject: [m: Measurement];
}>();
const waitingCount = computed(() =>
  props.objective.keyResults.reduce((n, kr) => n + kr.pending, 0),
);
// Closed until asked for, except when something waits for the Director.
const expanded = ref(
  props.overview.canManage &&
    props.objective.keyResults.some((kr) => kr.pending > 0),
);
const canManage = computed(() => props.overview.canManage);
const person = (id: string | null) =>
  id ? props.overview.people[id] || "—" : "Pa përgjegjës";
const scopeLabel = computed(() => {
  const o = props.objective;
  if (o.level === "department")
    return props.overview.departments.find((d) => d.id === o.department_id)
      ?.name;
  if (o.level === "product")
    return props.overview.projects.find((p) => p.id === o.project_id)?.name;
  return null;
});
const statusColor: Record<
  ObjectiveStatus,
  "neutral" | "primary" | "success" | "error"
> = {
  draft: "neutral",
  active: "primary",
  closed: "success",
  cancelled: "error",
};
const healthColor: Record<Health, "success" | "warning" | "error" | "neutral"> =
  {
    on_track: "success",
    at_risk: "warning",
    off_track: "error",
    no_data: "neutral",
  };
const canMeasure = (kr: KeyResultView) =>
  props.objective.status === "active" &&
  kr.status === "active" &&
  (canManage.value || kr.owner_id === props.overview.actor.id);
const barWidth = (p: number | null) => `${Math.round((p ?? 0) * 100)}%`;
const shortDate = formatDateSq;
const pendingOf = (kr: KeyResultView) =>
  kr.measurements.filter((m) => m.status === "submitted");
const recentOf = (kr: KeyResultView) =>
  kr.measurements.filter((m) => m.status !== "submitted").slice(0, 3);
</script>

<template>
  <UCard class="hr-card" :ui="{ body: 'p-0 sm:p-0' }">
    <template #header>
      <div class="flex flex-wrap items-center gap-x-6 gap-y-3">
        <div class="min-w-0 flex-1">
          <div class="flex flex-wrap items-center gap-2">
            <h3 class="text-base font-semibold text-highlighted">
              {{ objective.title }}
            </h3>
            <UBadge
              v-if="objective.status !== 'active'"
              :color="statusColor[objective.status]"
              variant="subtle"
            >
              {{ OBJECTIVE_STATUSES[objective.status] }}
            </UBadge>
            <UBadge
              v-else-if="objective.health"
              :color="healthColor[objective.health]"
              variant="subtle"
            >
              {{ HEALTH_LABELS[objective.health] }}
            </UBadge>
            <UBadge v-if="waitingCount" color="warning" variant="solid">
              {{ waitingCount }} për konfirmim
            </UBadge>
          </div>
          <p class="mt-1 text-xs text-muted">
            {{ scopeLabel || OBJECTIVE_LEVELS[objective.level] }} ·
            {{ person(objective.owner_id) }}
          </p>
        </div>
        <div class="flex w-full items-center gap-3 sm:w-64">
          <div
            class="h-2 flex-1 overflow-hidden rounded-full bg-elevated"
            role="progressbar"
            :aria-valuenow="
              objective.progress === null
                ? undefined
                : Math.round(objective.progress * 100)
            "
            aria-valuemin="0"
            aria-valuemax="100"
            :aria-label="`Progresi i objektivit ${objective.title}`"
          >
            <div
              v-if="objective.progress !== null"
              class="h-full rounded-full bg-primary"
              :style="{ width: barWidth(objective.progress) }"
            />
          </div>
          <strong class="w-12 text-right text-highlighted">{{
            formatPercent(objective.progress)
          }}</strong>
        </div>
        <UButton
          color="neutral"
          variant="ghost"
          :trailing-icon="
            expanded ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'
          "
          :label="expanded ? 'Mbyll' : 'Detajet'"
          :aria-expanded="expanded"
          @click="expanded = !expanded"
        />
      </div>
    </template>

    <div v-if="expanded">
      <div
        v-if="
          objective.description ||
          objective.dependencies ||
          parentTitle ||
          objective.closed_reason
        "
        class="space-y-1 border-b border-default px-4 py-3 text-sm text-muted"
      >
        <p v-if="objective.description">{{ objective.description }}</p>
        <p v-if="parentTitle">Pjesë e: {{ parentTitle }}</p>
        <p v-if="objective.dependencies" class="text-warning">
          Varet nga: {{ objective.dependencies }}
        </p>
        <p v-if="objective.closed_reason">
          Arsyeja: {{ objective.closed_reason }}
        </p>
      </div>

      <p
        v-if="!objective.keyResults.length"
        class="px-4 py-5 text-sm text-muted"
      >
        Shto të paktën një rezultat që matet me numër, pastaj aprovoje
        objektivin.
      </p>
      <ul v-else class="divide-y divide-default">
        <li
          v-for="kr in objective.keyResults"
          :key="kr.id"
          class="space-y-3 px-4 py-4"
          :class="{ 'opacity-60': kr.status === 'cancelled' }"
        >
          <div class="flex flex-wrap items-center gap-x-6 gap-y-2">
            <div class="min-w-0 flex-1">
              <p class="font-medium text-highlighted">
                {{ kr.title }}
                <UBadge
                  v-if="kr.status === 'cancelled'"
                  color="error"
                  variant="subtle"
                  size="sm"
                  class="ml-1"
                  >Anuluar</UBadge
                >
              </p>
              <p class="text-sm text-muted">
                Tani
                <strong class="text-highlighted">{{
                  kr.current === null
                    ? "ende pa vlerë"
                    : formatMetric(kr.current, kr)
                }}</strong>
                · synimi {{ formatMetric(kr.target, kr) }} ·
                {{ person(kr.owner_id) }}
              </p>
            </div>
            <div class="flex w-full items-center gap-3 sm:w-48">
              <div
                class="h-1.5 flex-1 overflow-hidden rounded-full bg-elevated"
              >
                <div
                  v-if="kr.progress !== null"
                  class="h-full rounded-full bg-primary"
                  :style="{ width: barWidth(kr.progress) }"
                />
              </div>
              <span class="w-12 text-right text-sm">{{
                formatPercent(kr.progress)
              }}</span>
            </div>
            <div class="flex gap-1">
              <UButton
                v-if="canMeasure(kr)"
                size="xs"
                variant="outline"
                label="Shëno vlerën"
                @click="emit('measure', kr)"
              />
              <UButton
                v-if="
                  canManage && ['draft', 'active'].includes(objective.status)
                "
                size="xs"
                variant="ghost"
                color="neutral"
                icon="i-lucide-pencil"
                aria-label="Edito rezultatin"
                @click="emit('editKr', kr)"
              />
            </div>
          </div>

          <div
            v-for="m in pendingOf(kr)"
            :key="m.id"
            class="flex flex-wrap items-center justify-between gap-2 rounded-lg border border-warning/40 bg-warning/5 p-3 text-sm"
          >
            <div class="min-w-0 flex-1">
              <p>
                {{ person(m.submitted_by) }} raportoi
                <strong>{{ formatMetric(m.value, kr) }}</strong>
                ({{ shortDate(m.measured_on) }})
              </p>
              <p class="text-muted">{{ m.evidence_note }}</p>
              <a
                v-if="m.evidence_url"
                :href="m.evidence_url"
                target="_blank"
                rel="noopener noreferrer"
                class="text-xs text-primary underline"
                >Hap dëshminë</a
              >
            </div>
            <div v-if="canManage" class="flex gap-1">
              <UButton
                size="xs"
                color="success"
                icon="i-lucide-check"
                label="Konfirmo"
                @click="emit('verify', m)"
              />
              <UButton
                size="xs"
                color="error"
                variant="outline"
                label="Refuzo"
                @click="emit('reject', m)"
              />
            </div>
          </div>

          <details class="text-xs text-muted">
            <summary class="cursor-pointer">Më shumë</summary>
            <p class="mt-1">
              {{ KR_DIRECTIONS[kr.direction] }}
              <template v-if="kr.baseline !== null">
                · filluam nga {{ formatMetric(kr.baseline, kr) }}</template
              >
              <template v-if="kr.due_on">
                · afati {{ shortDate(kr.due_on) }}</template
              >
              <template v-if="kr.weight !== 1">
                · pesha {{ kr.weight }}</template
              >
            </p>
            <ul class="mt-1 space-y-1">
              <li v-for="m in recentOf(kr)" :key="m.id">
                {{ shortDate(m.measured_on) }}:
                <strong class="text-default">{{
                  formatMetric(m.value, kr)
                }}</strong>
                · {{ MEASUREMENT_STATUSES[m.status] }}
                <template v-if="m.review_note"> · {{ m.review_note }}</template>
              </li>
            </ul>
          </details>
        </li>
      </ul>

      <div
        v-if="canManage"
        class="flex flex-wrap gap-2 border-t border-default px-4 py-3"
      >
        <template v-if="['draft', 'active'].includes(objective.status)">
          <UButton
            size="xs"
            variant="outline"
            icon="i-lucide-plus"
            label="Shto rezultat"
            @click="emit('addKr')"
          />
          <UButton
            size="xs"
            variant="outline"
            color="neutral"
            icon="i-lucide-pencil"
            label="Edito"
            @click="emit('edit')"
          />
          <UButton
            size="xs"
            variant="outline"
            color="neutral"
            icon="i-lucide-link"
            label="Varësitë"
            @click="emit('dependencies')"
          />
        </template>
        <UButton
          v-if="objective.status === 'draft'"
          size="xs"
          color="success"
          icon="i-lucide-badge-check"
          label="Aprovo"
          @click="emit('status', 'active')"
        />
        <UButton
          v-if="objective.status === 'active'"
          size="xs"
          variant="outline"
          color="success"
          icon="i-lucide-flag"
          label="Mbyll"
          @click="emit('status', 'closed')"
        />
        <UButton
          v-if="objective.status === 'closed'"
          size="xs"
          variant="outline"
          icon="i-lucide-rotate-ccw"
          label="Rihap"
          @click="emit('status', 'active')"
        />
        <UButton
          size="xs"
          variant="ghost"
          color="neutral"
          icon="i-lucide-history"
          label="Historia"
          class="ml-auto"
          @click="emit('history')"
        />
        <UButton
          v-if="['draft', 'active'].includes(objective.status)"
          size="xs"
          variant="ghost"
          color="error"
          label="Anulo"
          @click="emit('status', 'cancelled')"
        />
      </div>
    </div>
  </UCard>
</template>
