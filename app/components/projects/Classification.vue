<script setup lang="ts">
import { OBJECTIVE_STATUSES, type ObjectiveStatus } from "~~/shared/utils/okr";
import { PROJECT_TYPES, type ProjectType } from "~~/shared/utils/project-types";

const props = defineProps<{ projectId: string }>();
const emit = defineEmits<{ typeChanged: [type: ProjectType] }>();

type Data = {
  canManage: boolean;
  projectType: ProjectType;
  typeConfirmed: boolean;
  objectives: {
    id: string;
    title: string;
    status: ObjectiveStatus;
    note: string | null;
  }[];
  available: { id: string; title: string; status: ObjectiveStatus }[];
};
const data = ref<Data | null>(null);
const failed = ref(false);
const saving = ref(false);
const selectedType = ref<ProjectType>("internal_operations");
const objectiveId = ref<string | undefined>(undefined);
const note = ref("");
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);

const typeOptions = Object.entries(PROJECT_TYPES).map(([value, label]) => ({
  value,
  label,
}));
const objectiveOptions = computed(() =>
  (data.value?.available || []).map((o) => ({ value: o.id, label: o.title })),
);

async function load() {
  failed.value = false;
  try {
    data.value = await $fetch<Data>(
      `/api/projects/${props.projectId}/classification`,
    );
    selectedType.value = data.value.projectType;
  } catch (error) {
    failed.value = true;
    errorMessage.value = apiErrorMessage(error, "Klasifikimi nuk u ngarkua.");
  }
}
onMounted(load);

async function run(action: () => Promise<unknown>, done: string) {
  saving.value = true;
  errorMessage.value = "";
  successMessage.value = "";
  try {
    await action();
    await load();
    successMessage.value = done;
    return true;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Veprimi dështoi.");
    return false;
  } finally {
    saving.value = false;
  }
}
async function saveType() {
  const ok = await run(
    () =>
      $fetch(`/api/projects/${props.projectId}/classification`, {
        method: "PATCH",
        body: { projectType: selectedType.value },
      }),
    "Lloji i projektit u ruajt.",
  );
  if (ok) emit("typeChanged", selectedType.value);
}
async function link() {
  if (!objectiveId.value) return;
  const ok = await run(
    () =>
      $fetch(`/api/projects/${props.projectId}/objectives`, {
        method: "POST",
        body: { objectiveId: objectiveId.value, note: note.value },
      }),
    "Objektivi u lidh me projektin.",
  );
  if (ok) {
    objectiveId.value = undefined;
    note.value = "";
  }
}
const unlink = (id: string) =>
  run(
    () =>
      $fetch(`/api/projects/${props.projectId}/objectives/${id}`, {
        method: "DELETE",
      }),
    "Lidhja u hoq.",
  );
</script>

<template>
  <UCard class="hr-card">
    <template #header>
      <h2 class="font-semibold text-highlighted">Klasifikimi dhe objektivat</h2>
    </template>

    <div v-if="failed" class="space-y-2 text-sm">
      <p class="text-muted">Klasifikimi nuk u ngarkua.</p>
      <UButton
        size="sm"
        variant="outline"
        label="Provo përsëri"
        @click="load"
      />
    </div>
    <USkeleton v-else-if="!data" class="h-24 w-full" />
    <div v-else class="grid gap-6 lg:grid-cols-2">
      <div class="space-y-3">
        <p class="text-xs font-medium uppercase text-muted">
          Lloji i projektit
        </p>
        <div v-if="data.canManage" class="flex flex-wrap gap-2">
          <USelect
            v-model="selectedType"
            :items="typeOptions"
            class="w-full sm:w-72"
            aria-label="Lloji i projektit"
          />
          <UButton
            label="Ruaj llojin"
            :loading="saving"
            :disabled="data.typeConfirmed && selectedType === data.projectType"
            @click="saveType"
          />
        </div>
        <p v-else class="text-sm text-highlighted">
          {{ PROJECT_TYPES[data.projectType] }}
        </p>
        <p v-if="!data.typeConfirmed" class="text-xs text-warning">
          Lloji është vendosur automatikisht dhe pret konfirmim nga Drejtori.
        </p>
      </div>

      <div class="space-y-3">
        <p class="text-xs font-medium uppercase text-muted">
          Objektivat ku kontribuon
        </p>
        <p v-if="!data.objectives.length" class="text-sm text-muted">
          Ende pa objektiv të lidhur.
        </p>
        <ul v-else class="space-y-2">
          <li
            v-for="o in data.objectives"
            :key="o.id"
            class="flex items-start justify-between gap-2 rounded-lg border border-default p-2 text-sm"
          >
            <div class="min-w-0">
              <p class="text-highlighted">{{ o.title }}</p>
              <p class="text-xs text-muted">
                {{ OBJECTIVE_STATUSES[o.status] }}
                <template v-if="o.note"> · {{ o.note }}</template>
              </p>
            </div>
            <UButton
              v-if="data.canManage"
              size="xs"
              variant="ghost"
              color="error"
              icon="i-lucide-unlink"
              aria-label="Hiq lidhjen"
              :disabled="saving"
              @click="unlink(o.id)"
            />
          </li>
        </ul>
        <div v-if="data.canManage && data.available.length" class="space-y-2">
          <USelect
            v-model="objectiveId"
            :items="objectiveOptions"
            placeholder="Zgjidh objektivin"
            class="w-full"
            aria-label="Objektivi"
          />
          <div class="flex gap-2">
            <UInput
              v-model="note"
              class="flex-1"
              :maxlength="1000"
              placeholder="Si kontribuon? (opsionale)"
            />
            <UButton
              variant="outline"
              icon="i-lucide-link"
              label="Lidh"
              :disabled="!objectiveId"
              :loading="saving"
              @click="link"
            />
          </div>
        </div>
        <p
          v-else-if="data.canManage && !data.objectives.length"
          class="text-xs text-muted"
        >
          Krijo një objektiv te
          <NuxtLink to="/strategy" class="text-primary underline"
            >Strategjia</NuxtLink
          >
          për ta lidhur.
        </p>
      </div>
    </div>
  </UCard>
</template>
