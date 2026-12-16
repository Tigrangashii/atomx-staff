<script setup lang="ts">
import { formatDateSq } from "~~/shared/utils/okr";
import {
  daysBetween,
  periodKey,
  periodLabel,
  roadmapOutlook,
} from "~~/shared/utils/roadmap";
import type { PortfolioRoadmap } from "~/types/roadmap";

definePageMeta({ middleware: ["auth"] });

const data = ref<PortfolioRoadmap | null>(null);
const loading = ref(true);
const errorMessage = ref("");
useFeedbackToast(null, errorMessage);
const size = ref<"quarter" | "month">("quarter");
const ALL = "__all";
const projectFilter = ref(ALL);

async function load() {
  loading.value = true;
  errorMessage.value = "";
  try {
    data.value = await $fetch<PortfolioRoadmap>("/api/roadmap/overview");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Roadmap-i nuk u ngarkua.");
  } finally {
    loading.value = false;
  }
}
onMounted(load);

const outlook = computed(() =>
  roadmapOutlook(data.value?.milestones || [], data.value?.today || ""),
);
const items = computed(() =>
  (data.value?.milestones || []).filter(
    (m) =>
      m.status !== "cancelled" &&
      (projectFilter.value === ALL || m.project_id === projectFilter.value),
  ),
);
const projectName = (id: string) =>
  data.value?.projects.find((p) => p.id === id)?.name || "—";
const projectOptions = computed(() => [
  { value: ALL, label: "Të gjitha projektet" },
  ...(data.value?.projects || []).map((p) => ({ value: p.id, label: p.name })),
]);
const columns = computed(() => {
  const groups = new Map<string, typeof items.value>();
  for (const m of items.value) {
    if (!m.planned_date) continue;
    const key = periodKey(m.planned_date, size.value);
    groups.set(key, [...(groups.get(key) || []), m]);
  }
  return [...groups.entries()].sort(([a], [b]) => a.localeCompare(b));
});
const undated = computed(() => items.value.filter((m) => !m.planned_date));
const dated = computed(() =>
  items.value
    .filter((m) => m.planned_date)
    .sort((a, b) => a.planned_date!.localeCompare(b.planned_date!)),
);
const done = computed(
  () => items.value.filter((m) => m.status === "completed").length,
);
const late = computed(() =>
  dated.value.filter((m) => outlook.value.get(m.id)?.slipDays),
);
/** The nearest deadline that is still ahead. */
const next = computed(() =>
  dated.value.find(
    (m) =>
      m.status !== "completed" && m.planned_date! >= (data.value?.today || ""),
  ),
);

type Item = (typeof items.value)[number];
function stateOf(m: Item) {
  const o = outlook.value.get(m.id);
  if (m.status === "completed")
    return {
      icon: "i-lucide-check",
      node: "bg-success text-inverted",
      text: "text-success",
    };
  if (o?.overdue)
    return {
      icon: "i-lucide-triangle-alert",
      node: "bg-error text-inverted",
      text: "text-error",
    };
  if (o?.slipDays)
    return {
      icon: "i-lucide-clock",
      node: "bg-warning text-inverted",
      text: "text-warning",
    };
  if (m.status === "in_progress")
    return {
      icon: "i-lucide-play",
      node: "bg-primary text-inverted",
      text: "text-muted",
    };
  return {
    icon: "i-lucide-circle-dashed",
    node: "bg-elevated text-muted",
    text: "text-muted",
  };
}
function summaryOf(m: Item): string {
  const o = outlook.value.get(m.id);
  if (m.status === "completed") return "U arrit";
  if (!m.planned_date) return "Pa datë";
  if (o?.overdue) return `${o.slipDays} ditë me vonesë`;
  if (o?.slipDays) return `Mund të shtyhet ${o.slipDays} ditë`;
  const left = daysBetween(data.value!.today, m.planned_date);
  return left === 0 ? "Sot" : `Pas ${left} ditësh`;
}
const projectLink = (m: Item) => `/projects/${m.project_id}?tab=plan`;
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="Roadmap"
      description="Afatet kryesore të të gjitha projekteve, në një vend."
      icon="i-lucide-route"
    />

    <USkeleton v-if="loading" class="h-64 w-full" />
    <UCard v-else-if="!data" class="hr-card">
      <div class="flex justify-center py-6">
        <UButton label="Provo përsëri" @click="load" />
      </div>
    </UCard>
    <template v-else>
      <dl class="grid gap-3 sm:grid-cols-3">
        <div class="rounded-xl border border-default bg-default p-4">
          <dt class="text-xs text-muted">Të arritura</dt>
          <dd class="mt-1 text-xl font-semibold text-highlighted">
            {{ done }} nga {{ items.length }}
          </dd>
        </div>
        <div class="rounded-xl border border-default bg-default p-4">
          <dt class="text-xs text-muted">Me vonesë</dt>
          <dd
            class="mt-1 text-xl font-semibold"
            :class="late.length ? 'text-error' : 'text-success'"
          >
            {{ late.length || "Asnjë" }}
          </dd>
          <dd v-if="late[0]" class="mt-1 text-xs text-muted">
            {{ late[0].title }}
          </dd>
        </div>
        <div class="rounded-xl border border-default bg-default p-4">
          <dt class="text-xs text-muted">Afati i radhës</dt>
          <dd class="mt-1 font-semibold leading-snug text-highlighted">
            {{ next?.title || "Asnjë" }}
          </dd>
          <dd v-if="next" class="mt-1 text-xs text-muted">
            {{ projectName(next.project_id) }} ·
            {{ formatDateSq(next.planned_date) }}
          </dd>
        </div>
      </dl>

      <div class="flex flex-wrap items-center gap-3">
        <USelect
          v-model="projectFilter"
          :items="projectOptions"
          class="w-full sm:w-72"
          aria-label="Projekti"
        />
        <p class="text-sm text-muted">
          {{
            projectFilter === ALL
              ? "Po sheh afatet e të gjitha projekteve."
              : `Po sheh vetëm afatet e projektit ${projectName(projectFilter)}.`
          }}
        </p>
        <div class="ml-auto flex gap-1" role="group" aria-label="Grupimi">
          <UButton
            size="sm"
            :variant="size === 'quarter' ? 'solid' : 'ghost'"
            :aria-pressed="size === 'quarter'"
            label="Çdo 3 muaj"
            @click="size = 'quarter'"
          />
          <UButton
            size="sm"
            :variant="size === 'month' ? 'solid' : 'ghost'"
            :aria-pressed="size === 'month'"
            label="Çdo muaj"
            @click="size = 'month'"
          />
        </div>
      </div>

      <UCard v-if="!items.length" class="hr-card">
        <HrEmptyState
          icon="i-lucide-route"
          title="Ende pa afate"
          description="Afatet shtohen te faqja e secilit projekt, te skeda Plani."
        />
      </UCard>

      <section v-for="[key, list] in columns" :key="key" class="space-y-3">
        <h2 class="text-sm font-semibold uppercase tracking-wide text-muted">
          {{ periodLabel(key) }}
        </h2>
        <ol class="rounded-2xl border border-default bg-default p-3 sm:p-4">
          <li
            v-for="(m, i) in list"
            :key="m.id"
            class="relative flex gap-4"
            :class="{ 'pb-2': i < list.length - 1 }"
          >
            <span
              v-if="i < list.length - 1"
              class="absolute bottom-0 left-4 top-10 w-0.5 -translate-x-1/2 bg-elevated"
              aria-hidden="true"
            />
            <span
              class="z-10 mt-2 grid size-8 shrink-0 place-items-center rounded-full"
              :class="stateOf(m).node"
            >
              <UIcon :name="stateOf(m).icon" class="size-4" />
            </span>
            <NuxtLink
              :to="projectLink(m)"
              class="flex min-w-0 flex-1 flex-wrap items-center gap-x-4 gap-y-1 rounded-xl px-3 py-2 transition-colors hover:bg-elevated/60"
            >
              <span class="min-w-0 flex-1">
                <span class="block font-medium text-highlighted">{{
                  m.title
                }}</span>
                <span class="block text-xs text-muted">{{
                  projectName(m.project_id)
                }}</span>
              </span>
              <span class="text-right">
                <span class="block text-sm text-highlighted">{{
                  formatDateSq(m.planned_date)
                }}</span>
                <span class="block text-xs" :class="stateOf(m).text">{{
                  summaryOf(m)
                }}</span>
              </span>
            </NuxtLink>
          </li>
        </ol>
      </section>

      <section v-if="undated.length" class="space-y-3">
        <h2 class="text-sm font-semibold uppercase tracking-wide text-muted">
          Pa datë
        </h2>
        <ul
          class="space-y-2 rounded-2xl border border-default bg-default p-4 text-sm"
        >
          <li v-for="m in undated" :key="m.id">
            <NuxtLink :to="projectLink(m)" class="hover:underline">{{
              m.title
            }}</NuxtLink>
            <span class="text-xs text-muted">
              · {{ projectName(m.project_id) }}</span
            >
          </li>
        </ul>
      </section>
    </template>
  </section>
</template>
