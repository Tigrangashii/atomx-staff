<script setup lang="ts">
import {
  CURRENCIES,
  formatMoney,
  type Currency,
} from "~~/shared/utils/finance";
import { projectPeopleCost, skillCoverage } from "~~/shared/utils/staffing";
import type { CapacityData } from "~/types/capacity";

const props = defineProps<{ data: CapacityData }>();
const emit = defineEmits<{ saved: [message: string] }>();
const errorMessage = ref("");
useFeedbackToast(null, errorMessage);
const busy = ref(false);

const need = reactive({ projectId: "", skill: "", level: "3" });
const cost = reactive({
  profileId: "",
  monthlyCost: "",
  currency: "EUR" as Currency,
});

const projectName = (id: string) =>
  props.data.projects.find((p) => p.id === id)?.name || "—";
const coverage = computed(() =>
  skillCoverage(props.data.skillNeeds, props.data.people, props.data.today),
);
const peopleCost = computed(() =>
  projectPeopleCost(props.data.costs, props.data.people, props.data.today),
);
const projectOptions = computed(() =>
  props.data.projects.map((p) => ({ value: p.id, label: p.name })),
);
const peopleOptions = computed(() =>
  props.data.people.map((p) => ({ value: p.id, label: p.name })),
);
const levels = [1, 2, 3, 4, 5].map((n) => ({
  value: String(n),
  label: `Niveli ${n}+`,
}));

// Choosing a person shows what is recorded for them.
watch(
  () => cost.profileId,
  (id) => {
    const current = props.data.costs.find((c) => c.profile_id === id);
    cost.monthlyCost = current ? String(current.monthly_cost) : "";
    cost.currency = (current?.currency || "EUR") as Currency;
  },
);

async function post(url: string, body: object, done: string) {
  busy.value = true;
  errorMessage.value = "";
  try {
    await $fetch(url, { method: "POST", body });
    emit("saved", done);
    return true;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Nuk u ruajt.");
    return false;
  } finally {
    busy.value = false;
  }
}
async function addNeed() {
  const ok = await post(
    "/api/capacity/skill-needs",
    { ...need, level: Number(need.level) },
    "Aftësia e nevojshme u shtua.",
  );
  if (ok) need.skill = "";
}
const removeNeed = (projectId: string, skill: string) =>
  post(
    "/api/capacity/skill-needs",
    { projectId, skill, level: null },
    "U hoq.",
  );
const saveCost = () =>
  post(
    "/api/capacity/costs",
    {
      profileId: cost.profileId,
      currency: cost.currency,
      // A number input can hand back a number or an empty string.
      monthlyCost:
        String(cost.monthlyCost) === "" ? null : Number(cost.monthlyCost),
    },
    "Kostoja u ruajt.",
  );
const totals = (t: Record<string, number>) =>
  Object.entries(t)
    .map(([currency, value]) => formatMoney(value, currency))
    .join(" + ");
</script>

<template>
  <div class="grid items-start gap-4 lg:grid-cols-2">
    <UCard class="hr-card">
      <template #header>
        <h2 class="font-semibold text-highlighted">
          Aftësitë që kërkojnë projektet
        </h2>
      </template>
      <div class="space-y-3 text-sm">
        <p v-if="!coverage.length" class="text-muted">
          Ende pa aftësi të kërkuara.
        </p>
        <div
          v-for="c in coverage"
          :key="`${c.project_id}-${c.skill}`"
          class="flex flex-wrap items-center gap-2"
        >
          <UBadge
            :color="c.covered.length ? 'success' : 'error'"
            variant="subtle"
            >{{ c.covered.length ? "Mbuluar" : "Mungon" }}</UBadge
          >
          <span class="min-w-0 flex-1">
            <strong class="text-highlighted">{{ c.skill }}</strong>
            (niveli {{ c.min_level }}+) · {{ projectName(c.project_id) }}
            <span v-if="c.covered.length" class="text-muted">
              · {{ c.covered.join(", ") }}</span
            >
          </span>
          <UButton
            v-if="data.canAllocate"
            size="xs"
            color="neutral"
            variant="ghost"
            icon="i-lucide-x"
            :aria-label="`Hiq aftësinë ${c.skill}`"
            :disabled="busy"
            @click="removeNeed(c.project_id, c.skill)"
          />
        </div>
        <form
          v-if="data.canAllocate"
          class="flex flex-wrap gap-2 border-t border-default pt-3"
          @submit.prevent="addNeed"
        >
          <USelect
            v-model="need.projectId"
            :items="projectOptions"
            placeholder="Projekti"
            size="sm"
            class="w-40"
            aria-label="Projekti"
          />
          <UInput
            v-model="need.skill"
            placeholder="Aftësia"
            size="sm"
            class="min-w-32 flex-1"
            :maxlength="80"
            aria-label="Aftësia"
          />
          <USelect
            v-model="need.level"
            :items="levels"
            size="sm"
            class="w-28"
            aria-label="Niveli"
          />
          <UButton
            type="submit"
            size="sm"
            variant="outline"
            label="Shto"
            :disabled="!need.projectId || need.skill.trim().length < 2 || busy"
          />
        </form>
      </div>
    </UCard>

    <UCard v-if="data.canAllocate" class="hr-card">
      <template #header>
        <h2 class="font-semibold text-highlighted">Kostoja e ekipit në muaj</h2>
        <p class="text-xs text-muted">Konfidenciale: e sheh vetëm Drejtori.</p>
      </template>
      <div class="space-y-3 text-sm">
        <p v-if="!peopleCost.length" class="text-muted">
          Asnjë alokim aktiv sot.
        </p>
        <div
          v-for="r in peopleCost"
          :key="r.projectId"
          class="flex flex-wrap justify-between gap-2"
        >
          <span>{{ projectName(r.projectId) }}</span>
          <span class="text-right">
            <strong class="text-highlighted">{{
              totals(r.totals) || "e panjohur"
            }}</strong>
            <span v-if="r.missing.length" class="block text-xs text-warning">
              pa kosto të regjistruar: {{ r.missing.join(", ") }}
            </span>
          </span>
        </div>
        <form
          class="flex flex-wrap gap-2 border-t border-default pt-3"
          @submit.prevent="saveCost"
        >
          <USelect
            v-model="cost.profileId"
            :items="peopleOptions"
            placeholder="Punonjësi"
            size="sm"
            class="w-40"
            aria-label="Punonjësi"
          />
          <UInput
            v-model="cost.monthlyCost"
            type="number"
            min="0"
            step="0.01"
            placeholder="Kosto mujore"
            size="sm"
            class="w-32"
            aria-label="Kosto mujore"
          />
          <USelect
            v-model="cost.currency"
            :items="CURRENCIES.map((c) => ({ label: c, value: c }))"
            size="sm"
            class="w-24"
            aria-label="Monedha"
          />
          <UButton
            type="submit"
            size="sm"
            variant="outline"
            label="Ruaj"
            :disabled="!cost.profileId || busy"
          />
        </form>
      </div>
    </UCard>
  </div>
</template>
