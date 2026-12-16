<script setup lang="ts">
import type { LoadState } from "~~/shared/utils/capacity";
import { formatDateSq } from "~~/shared/utils/okr";
import type { CapacityData, CapacityPerson } from "~/types/capacity";

definePageMeta({ middleware: ["auth", "permissions"] });

const data = ref<CapacityData | null>(null);
const loading = ref(true);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);
const ALL = "__all";
const department = ref(ALL);
const selectedId = ref<string | null>(null);
const modalOpen = ref(false);
const newDepartment = ref("");
const departmentOpen = ref(false);
const savingDepartment = ref(false);
const departmentError = ref("");
watch(departmentOpen, (isOpen) => {
  if (!isOpen) return;
  newDepartment.value = "";
  departmentError.value = "";
});

async function load() {
  loading.value = !data.value;
  errorMessage.value = "";
  try {
    data.value = (await $fetch("/api/capacity")) as unknown as CapacityData;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Kapaciteti nuk u ngarkua.");
  } finally {
    loading.value = false;
  }
}
onMounted(load);
async function changed(message: string) {
  successMessage.value = "";
  await load();
  if (!errorMessage.value) successMessage.value = message;
}
async function addDepartment() {
  if (newDepartment.value.trim().length < 2 || savingDepartment.value) return;
  savingDepartment.value = true;
  departmentError.value = "";
  try {
    await $fetch("/api/capacity/departments", {
      method: "POST",
      body: { name: newDepartment.value },
    });
    departmentOpen.value = false;
    await changed("Departamenti u shtua.");
  } catch (error) {
    departmentError.value = apiErrorMessage(error, "Departamenti nuk u shtua.");
  } finally {
    savingDepartment.value = false;
  }
}

const departmentOptions = computed(() => [
  { value: ALL, label: "Të gjitha departamentet" },
  ...(data.value?.departments || []).map((d) => ({
    value: d.id,
    label: d.name,
  })),
]);
/** Busiest first, so the person who needs help is at the top. */
const people = computed(() =>
  (data.value?.people || [])
    .filter(
      (p) => department.value === ALL || p.departmentId === department.value,
    )
    .sort((a, b) => share(b) - share(a)),
);
const selected = computed(
  () => data.value?.people.find((p) => p.id === selectedId.value) || null,
);
const departmentName = (id: string | null) =>
  data.value?.departments.find((d) => d.id === id)?.name;
const personName = (id: string) =>
  data.value?.people.find((p) => p.id === id)?.name || "—";
const projectName = (id: string) =>
  data.value?.projects.find((p) => p.id === id)?.name || "—";
function open(id: string) {
  selectedId.value = id;
  modalOpen.value = true;
}

const STATES: Record<LoadState, { label: string; badge: string; bar: string }> =
  {
    over: {
      label: "Ka shumë punë",
      badge: "bg-error/15 text-error",
      bar: "bg-error",
    },
    ok: {
      label: "Mirë i ngarkuar",
      badge: "bg-success/15 text-success",
      bar: "bg-success",
    },
    under: {
      label: "Ka vend",
      badge: "bg-primary/15 text-primary",
      bar: "bg-primary",
    },
    away: {
      label: "Në pushim",
      badge: "bg-elevated text-muted",
      bar: "bg-accented",
    },
    unknown: {
      label: "Pa orar",
      badge: "bg-elevated text-muted",
      bar: "bg-accented",
    },
  };
const thisWeek = (p: CapacityPerson) => p.weeks[0]!;
function share(p: CapacityPerson): number {
  const w = thisWeek(p);
  if (!w.availableHours) return 0;
  return Math.max(w.plannedHours / w.availableHours, w.allocationPercent / 100);
}
const width = (p: CapacityPerson) => {
  const w = thisWeek(p);
  return w.availableHours
    ? `${Math.min(100, Math.round((w.plannedHours / w.availableHours) * 100))}%`
    : "0%";
};
const names = (state: LoadState) =>
  people.value.filter((p) => thisWeek(p).state === state).map((p) => p.name);
const shortDate = (date: string) => formatDateSq(date).replace(/ \d{4}$/, "");

const NuxtLink = resolveComponent("NuxtLink");
const warnings = computed(() => {
  const risks = data.value?.risks;
  if (!risks) return [];
  return [
    ...risks.unassigned.map((t) => ({
      key: t.id,
      icon: "i-lucide-user-x",
      text: `"${t.title}" nuk ia ka caktuar askush`,
      detail: projectName(t.projectId),
      to: `/projects/${t.projectId}?task=${t.id}`,
    })),
    ...risks.leaveConflicts.map((c) => ({
      key: `${c.profileId}-${c.number}`,
      icon: "i-lucide-calendar-x",
      text: `"${c.title}" ka afat kur ${personName(c.profileId)} është në pushim`,
      detail: `Detyra #${c.number}`,
      to: "",
    })),
    ...risks.singlePerson.map((x) => ({
      key: `single-${x.projectId}`,
      icon: "i-lucide-user-round",
      text: `${projectName(x.projectId)} varet vetëm nga ${personName(x.profileId)}`,
      detail: `${x.tasks} detyra të hapura`,
      to: `/projects/${x.projectId}`,
    })),
  ];
});
</script>

<template>
  <section class="hr-page space-y-6">
    <HrPageHeader
      title="Kapaciteti"
      description="Kush ka shumë punë dhe kush ka vend për më shumë."
      icon="i-lucide-gauge"
    >
      <UButton
        v-if="data"
        icon="i-lucide-plus"
        label="Shto departament"
        @click="departmentOpen = true"
      />
    </HrPageHeader>
    <USkeleton v-if="loading" class="h-64 w-full" />
    <UCard v-else-if="!data" class="hr-card">
      <div class="flex justify-center py-6">
        <UButton label="Provo përsëri" @click="load" />
      </div>
    </UCard>
    <template v-else>
      <details class="rounded-2xl border border-default bg-default p-4">
        <summary class="cursor-pointer font-medium text-highlighted">
          {{ data.canAllocate ? "Aftësitë dhe kostot" : "Aftësitë" }}
          <span class="ml-2 text-sm font-normal text-muted">
            · {{ data.departments.length }} departamente
          </span>
        </summary>
        <div class="mt-4 space-y-4">
          <p v-if="data.departments.length" class="flex flex-wrap gap-2">
            <UBadge
              v-for="d in data.departments"
              :key="d.id"
              color="neutral"
              variant="subtle"
              >{{ d.name }}</UBadge
            >
          </p>
          <CapacitySkillsCosts :data="data" @saved="changed" />
        </div>
      </details>

      <CapacityTeams />

      <!-- The answer in two sentences. -->
      <div class="grid gap-3 sm:grid-cols-2">
        <div class="rounded-2xl border border-default bg-default p-4">
          <p class="flex items-center gap-2 text-sm text-muted">
            <span class="size-2 rounded-full bg-error" /> Kanë shumë punë këtë
            javë
          </p>
          <p class="mt-1 text-lg font-semibold text-highlighted">
            {{ names("over").join(", ") || "Askush" }}
          </p>
        </div>
        <div class="rounded-2xl border border-default bg-default p-4">
          <p class="flex items-center gap-2 text-sm text-muted">
            <span class="size-2 rounded-full bg-primary" /> Mund të marrin punë
            tjetër
          </p>
          <p class="mt-1 text-lg font-semibold text-highlighted">
            {{ names("under").join(", ") || "Askush" }}
          </p>
        </div>
      </div>

      <section class="space-y-3">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <h2 class="text-lg font-semibold text-highlighted">
            Ekipi këtë javë
          </h2>
          <USelect
            v-if="data.departments.length"
            v-model="department"
            :items="departmentOptions"
            class="w-full sm:w-60"
            aria-label="Departamenti"
          />
        </div>

        <ul class="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
          <li v-for="p in people" :key="p.id">
            <button
              type="button"
              class="flex h-full w-full flex-col gap-4 rounded-2xl border border-default bg-default p-5 text-left transition-colors hover:border-primary/60"
              @click="open(p.id)"
            >
              <span class="flex items-center gap-3">
                <span
                  class="grid size-10 shrink-0 place-items-center rounded-full bg-primary/15 font-semibold text-primary"
                  >{{ p.name.slice(0, 1).toUpperCase() }}</span
                >
                <span class="min-w-0 flex-1">
                  <span class="block font-semibold text-highlighted">{{
                    p.name
                  }}</span>
                  <span class="block truncate text-xs text-muted">{{
                    departmentName(p.departmentId) || "Pa departament"
                  }}</span>
                </span>
                <span
                  class="shrink-0 rounded-full px-2.5 py-1 text-xs font-medium"
                  :class="STATES[thisWeek(p).state].badge"
                  >{{ STATES[thisWeek(p).state].label }}</span
                >
              </span>

              <span class="block">
                <span class="flex items-baseline gap-1">
                  <strong class="text-2xl text-highlighted"
                    >{{ thisWeek(p).plannedHours }}h</strong
                  >
                  <span class="text-sm text-muted">
                    punë nga
                    {{ thisWeek(p).availableHours ?? "?" }}h në dispozicion
                  </span>
                </span>
                <span
                  class="mt-2 block h-2 overflow-hidden rounded-full bg-elevated"
                >
                  <span
                    class="block h-full rounded-full"
                    :class="STATES[thisWeek(p).state].bar"
                    :style="{ width: width(p) }"
                  />
                </span>
                <span
                  v-if="thisWeek(p).allocationPercent > 100"
                  class="mt-2 block text-xs text-error"
                >
                  Është ndarë nëpër projekte
                  {{ thisWeek(p).allocationPercent }}% (më shumë se 100%).
                </span>
              </span>

              <span class="mt-auto block border-t border-default pt-3">
                <span class="mb-2 block text-xs text-muted">
                  {{ p.openTasks }} detyra të hapura · javët e ardhshme
                </span>
                <span class="flex gap-1.5">
                  <span
                    v-for="w in p.weeks.slice(1)"
                    :key="w.weekStart"
                    class="flex-1 text-center"
                    :title="`${shortDate(w.weekStart)}: ${STATES[w.state].label}, ${w.plannedHours}h`"
                  >
                    <span
                      class="block h-2 rounded-full"
                      :class="STATES[w.state].bar"
                    />
                    <span class="mt-1 block text-[10px] text-muted">{{
                      shortDate(w.weekStart)
                    }}</span>
                  </span>
                </span>
              </span>
            </button>
          </li>
        </ul>
        <p class="text-xs text-muted">
          Kliko një person për orarin, aftësitë dhe projektet.
        </p>
      </section>

      <CapacityAssignProposals
        v-if="data.canAllocate && data.risks.unassigned.length"
        :count="data.risks.unassigned.length"
        @assigned="changed"
      />

      <section v-if="warnings.length" class="space-y-3">
        <h2 class="text-lg font-semibold text-highlighted">Kërkon vëmendje</h2>
        <ul
          class="divide-y divide-default rounded-2xl border border-default bg-default"
        >
          <li v-for="w in warnings" :key="w.key">
            <component
              :is="w.to ? NuxtLink : 'div'"
              :to="w.to || undefined"
              class="flex items-center gap-3 p-4"
              :class="{ 'hover:bg-elevated/60': w.to }"
            >
              <UIcon :name="w.icon" class="size-5 shrink-0 text-warning" />
              <span class="min-w-0 flex-1">
                <span class="block text-sm text-highlighted">{{ w.text }}</span>
                <span class="block text-xs text-muted">{{ w.detail }}</span>
              </span>
              <UIcon
                v-if="w.to"
                name="i-lucide-chevron-right"
                class="size-4 shrink-0 text-muted"
              />
            </component>
          </li>
        </ul>
      </section>

      <UModal
        v-model:open="departmentOpen"
        title="Shto departament"
        description="P.sh. Inxhinieri, Marketing, Shitje."
      >
        <template #body>
          <form class="space-y-4" @submit.prevent="addDepartment">
            <UAlert
              v-if="departmentError"
              color="error"
              variant="subtle"
              :description="departmentError"
            />
            <UFormField label="Emri i departamentit" required>
              <UInput
                v-model="newDepartment"
                class="w-full"
                :maxlength="80"
                autofocus
              />
            </UFormField>
            <div class="flex justify-end gap-2">
              <UButton
                type="button"
                color="neutral"
                variant="outline"
                label="Anulo"
                @click="departmentOpen = false"
              />
              <UButton
                type="submit"
                label="Shto"
                :loading="savingDepartment"
                :disabled="newDepartment.trim().length < 2"
              />
            </div>
          </form>
        </template>
      </UModal>

      <CapacityPersonModal
        v-model:open="modalOpen"
        :data="data"
        :person="selected"
        @changed="changed"
      />
    </template>
  </section>
</template>
