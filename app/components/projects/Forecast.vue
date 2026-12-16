<script setup lang="ts">
import {
  analyzePlan,
  MIN_DONE_TASKS,
  MIN_PAST_MILESTONES,
  pastSlip,
  taskPace,
} from "~~/shared/utils/forecast";
import { formatDateSq } from "~~/shared/utils/okr";
import type { RoadmapData } from "~/types/roadmap";

const props = defineProps<{ data: RoadmapData }>();
const NONE = "__none";

const plan = computed(() =>
  analyzePlan(props.data.milestones, props.data.today),
);
const history = computed(() => pastSlip(props.data.milestones));
const pace = computed(() => taskPace(props.data.tasks, props.data.today));
const title = (id: string) =>
  props.data.milestones.find((m) => m.id === id)?.title || "—";
const days = (n: number) => `${n} ditë`;

// "What happens if this slips?" Nothing is saved.
const picked = ref(NONE);
const delay = ref(7);
const openMilestones = computed(() =>
  props.data.milestones.filter(
    (m) => m.planned_date && ["planned", "in_progress"].includes(m.status),
  ),
);
const options = computed(() => [
  { value: NONE, label: "Zgjidh milestone-in" },
  ...openMilestones.value.map((m) => ({ value: m.id, label: m.title })),
]);
const whatIf = computed(() => {
  const n = Number(delay.value);
  if (picked.value === NONE || !plan.value || !(n > 0 && n <= 365)) return null;
  const after = analyzePlan(props.data.milestones, props.data.today, {
    id: picked.value,
    days: n,
  })!;
  return {
    end: after.forecastEnd,
    extra: after.slipDays - plan.value.slipDays,
    moved: Object.keys(after.forecast)
      .filter(
        (id) =>
          id !== picked.value &&
          after.forecast[id]! > plan.value!.forecast[id]!,
      )
      .map((id) => ({ id, date: after.forecast[id]! })),
  };
});
</script>

<template>
  <section
    v-if="plan && openMilestones.length"
    class="space-y-3 rounded-lg border border-default p-3 text-sm"
    aria-label="Parashikimi"
  >
    <h3 class="font-semibold text-highlighted">Parashikimi</h3>
    <p>
      Përfundimi sipas planit:
      <strong>{{ formatDateSq(plan.plannedEnd) }}</strong
      >.
      <template v-if="plan.slipDays">
        Me vonesat e sotme:
        <strong class="text-error"
          >jo më herët se {{ formatDateSq(plan.forecastEnd) }} (+{{
            days(plan.slipDays)
          }})</strong
        >.
      </template>
      <span v-else class="text-success">Deri tani pa vonesë.</span>
    </p>
    <p v-if="plan.critical.length">
      <span class="text-muted">Rruga kritike:</span>
      {{ plan.critical.map(title).join(" → ") }}. Një ditë vonesë këtu e shtyn
      gjithë projektin.
    </p>
    <p class="text-muted">
      <template v-if="history">
        Nga {{ history.count }} milestone të përfunduar, vonesa tipike ka qenë
        {{ days(history.typical) }}, më e madhja {{ days(history.worst) }}.
      </template>
      <template v-else>
        Pa mjaft histori për të vlerësuar vonesat (duhen
        {{ MIN_PAST_MILESTONES }} milestone të përfunduar).
      </template>
      <template v-if="pace.perWeek !== null && pace.open">
        Me ritmin e fundit ({{ pace.perWeek }} detyra në javë),
        {{ pace.open }} detyrat e hapura kërkojnë rreth
        {{ pace.weeksLeft }} javë.
      </template>
      <template v-else-if="pace.open">
        Ritmi i detyrave nuk dihet ende (u përfunduan {{ pace.done }} në 8 javët
        e fundit, duhen {{ MIN_DONE_TASKS }}).
      </template>
    </p>

    <div class="space-y-2 border-t border-default pt-3">
      <div class="flex flex-wrap items-center gap-2">
        <span>Po sikur të vonohet</span>
        <USelect
          v-model="picked"
          :items="options"
          size="sm"
          class="w-64"
          aria-label="Milestone-i që vonohet"
        />
        <UInput
          v-model="delay"
          type="number"
          min="1"
          max="365"
          size="sm"
          class="w-20"
          aria-label="Ditët e vonesës"
        />
        <span>ditë?</span>
      </div>
      <div v-if="whatIf" aria-live="polite">
        <p v-if="whatIf.extra > 0" class="text-error">
          Projekti shtyhet {{ days(whatIf.extra) }}, te
          {{ formatDateSq(whatIf.end) }}.
        </p>
        <p v-else class="text-success">Data e përfundimit nuk ndryshon.</p>
        <ul v-if="whatIf.moved.length" class="mt-1 list-disc pl-5 text-muted">
          <li v-for="x in whatIf.moved" :key="x.id">
            {{ title(x.id) }} shkon te {{ formatDateSq(x.date) }}
          </li>
        </ul>
      </div>
    </div>
    <p class="text-xs text-muted">
      Llogaritet nga datat dhe varësitë, duke supozuar se çdo hap kërkon aq kohë
      sa është planifikuar. Nuk përfshin ngarkesën e ekipit.
    </p>
  </section>
</template>
