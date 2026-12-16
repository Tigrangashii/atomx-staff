<script setup lang="ts">
import { formatDateSq, formatMetric, formatPercent } from "~~/shared/utils/okr";
import { daysBetween } from "~~/shared/utils/roadmap";
import type { KeyResultView, StrategyOverview } from "~/types/strategy";

/** The employee's view: the numbers they answer for, and one button each. */
const props = defineProps<{ overview: StrategyOverview }>();
defineEmits<{ measure: [kr: KeyResultView] }>();

const active = computed(() =>
  props.overview.objectives.filter((o) => o.status === "active"),
);
const mine = computed(() =>
  active.value.flatMap((objective) =>
    objective.keyResults
      .filter(
        (kr) =>
          kr.status === "active" && kr.owner_id === props.overview.actor.id,
      )
      .map((kr) => {
        const due = kr.due_on || props.overview.period?.ends_on || null;
        return {
          kr,
          objective,
          waiting: kr.measurements.find((m) => m.status === "submitted"),
          due,
          daysLeft: due ? daysBetween(props.overview.today, due) : null,
        };
      }),
  ),
);
const timeLeft = (days: number) =>
  days < 0
    ? `${-days} ditë pas afatit`
    : days === 0
      ? "Afati është sot"
      : `${days} ditë të mbetura`;
const width = (p: number | null) => `${Math.round((p ?? 0) * 100)}%`;
</script>

<template>
  <div class="space-y-8">
    <section class="space-y-4">
      <div>
        <h2 class="text-lg font-semibold text-highlighted">
          Numrat për të cilët përgjigjesh
        </h2>
        <p class="text-sm text-muted">
          Kur ndryshon diçka, shëno vlerën e re. Drejtori e konfirmon.
        </p>
      </div>

      <div
        v-if="!mine.length"
        class="rounded-2xl border border-dashed border-default p-8 text-center text-sm text-muted"
      >
        Tani nuk ke asnjë numër për të raportuar.
      </div>

      <div v-else class="grid gap-4 lg:grid-cols-2">
        <article
          v-for="row in mine"
          :key="row.kr.id"
          class="flex flex-col gap-5 rounded-2xl border border-default bg-gradient-to-br from-primary/8 via-default to-default p-5 shadow-sm transition-colors hover:border-primary/50 sm:p-6"
        >
          <div class="flex items-start justify-between gap-4">
            <div class="min-w-0 space-y-3">
              <div>
                <h3 class="text-base font-semibold text-highlighted">
                  {{ row.kr.title }}
                </h3>
                <p class="mt-0.5 line-clamp-2 text-xs text-muted">
                  {{ row.objective.title }}
                </p>
              </div>
              <div>
                <p
                  class="text-3xl font-bold tracking-tight text-highlighted sm:text-4xl"
                >
                  {{
                    row.kr.current === null
                      ? "—"
                      : formatMetric(row.kr.current, row.kr)
                  }}
                </p>
                <p class="mt-1 text-sm text-muted">
                  Synimi: {{ formatMetric(row.kr.target, row.kr) }}
                </p>
              </div>
            </div>
            <StrategyProgressRing
              :value="row.kr.progress"
              :label="`Progresi: ${row.kr.title}`"
            />
          </div>

          <div
            v-if="row.waiting"
            class="flex items-center gap-2 rounded-xl bg-warning/10 px-3 py-2 text-sm text-warning"
          >
            <UIcon name="i-lucide-hourglass" class="size-4 shrink-0" />
            Dërgove {{ formatMetric(row.waiting.value, row.kr) }}, pret
            konfirmimin e Drejtorit.
          </div>

          <div
            class="mt-auto flex flex-wrap items-center justify-between gap-3 border-t border-default pt-4"
          >
            <span
              v-if="row.daysLeft !== null"
              class="flex items-center gap-1.5 text-xs"
              :class="row.daysLeft < 0 ? 'text-error' : 'text-muted'"
              :title="formatDateSq(row.due)"
            >
              <UIcon name="i-lucide-calendar-clock" class="size-4" />
              {{ timeLeft(row.daysLeft) }}
            </span>
            <UButton
              class="ml-auto rounded-full"
              icon="i-lucide-plus"
              label="Shëno vlerën e re"
              :variant="row.waiting ? 'soft' : 'solid'"
              @click="$emit('measure', row.kr)"
            />
          </div>
        </article>
      </div>
    </section>

    <section v-if="active.length" class="space-y-4">
      <h2 class="text-lg font-semibold text-highlighted">
        Objektivat ku bën pjesë
      </h2>
      <ul class="grid gap-3 lg:grid-cols-2">
        <li
          v-for="o in active"
          :key="o.id"
          class="flex items-center gap-4 rounded-2xl border border-default bg-default p-4"
        >
          <span
            class="grid size-10 shrink-0 place-items-center rounded-xl bg-primary/10 text-primary"
          >
            <UIcon name="i-lucide-target" class="size-5" />
          </span>
          <div class="min-w-0 flex-1 space-y-2">
            <div class="flex items-start justify-between gap-3">
              <span class="min-w-0 text-sm font-medium text-highlighted">{{
                o.title
              }}</span>
              <strong class="shrink-0 text-sm text-highlighted">{{
                formatPercent(o.progress)
              }}</strong>
            </div>
            <div class="h-1.5 overflow-hidden rounded-full bg-elevated">
              <div
                class="h-full rounded-full bg-primary"
                :style="{ width: width(o.progress) }"
              />
            </div>
          </div>
        </li>
      </ul>
    </section>
  </div>
</template>
