<script setup lang="ts">
import { OBJECTIVE_LEVELS, PERIOD_KINDS } from "~~/shared/utils/okr";
import type { ObjectiveView, StrategyOverview } from "~/types/strategy";

const props = defineProps<{
  overview: StrategyOverview;
  objective: ObjectiveView | null;
}>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const form = reactive({
  periodId: "",
  parentId: NONE,
  level: "company",
  departmentId: NONE,
  projectId: NONE,
  ownerId: "",
  title: "",
  description: "",
  confidence: null as number | null,
});
const saving = ref(false);
const errorMessage = ref("");

const levels = Object.entries(OBJECTIVE_LEVELS).map(([value, label]) => ({
  value,
  label,
}));
const periods = computed(() =>
  props.overview.periods.map((p) => ({
    value: p.id,
    label: `${p.label} (${PERIOD_KINDS[p.kind]})`,
  })),
);
const staff = computed(() =>
  props.overview.staff.map((s) => ({
    value: s.id,
    label: s.full_name || "Pa emër",
  })),
);
const departments = computed(() => [
  { value: NONE, label: "Zgjidh departamentin" },
  ...props.overview.departments.map((d) => ({ value: d.id, label: d.name })),
]);
const projects = computed(() => [
  { value: NONE, label: "Zgjidh produktin ose projektin" },
  ...props.overview.projects.map((p) => ({
    value: p.id,
    label: p.is_active ? p.name : `${p.name} (joaktiv)`,
  })),
]);
// Parents: any non-cancelled objective of the current period except itself.
const parents = computed(() => [
  { value: NONE, label: "Pa objektiv prind" },
  ...props.overview.objectives
    .filter((o) => o.id !== props.objective?.id && o.status !== "cancelled")
    .map((o) => ({ value: o.id, label: o.title })),
]);

watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  const o = props.objective;
  Object.assign(form, {
    periodId: o?.period_id || props.overview.period?.id || "",
    parentId: o?.parent_id || NONE,
    level: o?.level || "company",
    departmentId: o?.department_id || NONE,
    projectId: o?.project_id || NONE,
    ownerId: o?.owner_id || props.overview.actor.id,
    title: o?.title || "",
    description: o?.description || "",
    confidence:
      o?.confidence === null || o?.confidence === undefined
        ? null
        : Math.round(o.confidence * 100),
  });
});

async function save() {
  if (form.title.trim().length < 3) {
    errorMessage.value = "Titulli duhet të ketë të paktën 3 karaktere.";
    return;
  }
  const confidence =
    form.confidence === null || (form.confidence as unknown) === ""
      ? null
      : Number(form.confidence) / 100;
  saving.value = true;
  errorMessage.value = "";
  const body = {
    periodId: form.periodId,
    parentId: form.parentId === NONE ? null : form.parentId,
    level: form.level,
    departmentId: form.departmentId === NONE ? null : form.departmentId,
    projectId: form.projectId === NONE ? null : form.projectId,
    ownerId: form.ownerId,
    title: form.title,
    description: form.description,
    confidence,
    revision: props.objective?.revision,
  };
  try {
    if (props.objective)
      await $fetch(`/api/strategy/objectives/${props.objective.id}`, {
        method: "PATCH",
        body,
      });
    else await $fetch("/api/strategy/objectives", { method: "POST", body });
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Objektivi nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    :title="objective ? 'Edito objektivin' : 'Objektiv i ri'"
    description="Objektivi përshkruan çfarë duam të arrijmë. Suksesi matet vetëm me Key Results."
    :ui="{ content: 'sm:max-w-2xl' }"
  >
    <template #body>
      <form class="space-y-4" @submit.prevent="save">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <UFormField label="Titulli" required>
          <UInput
            v-model="form.title"
            class="w-full"
            :maxlength="200"
            placeholder="p.sh. Lansimi i suksesshëm i produktit në tregun e ri"
          />
        </UFormField>
        <UFormField label="Përshkrimi" hint="Opsionale">
          <UTextarea
            v-model="form.description"
            :rows="3"
            class="w-full"
            :maxlength="4000"
          />
        </UFormField>
        <div class="grid gap-4 sm:grid-cols-2">
          <UFormField label="Periudha" required>
            <USelect v-model="form.periodId" :items="periods" class="w-full" />
          </UFormField>
          <UFormField label="Niveli" required>
            <USelect v-model="form.level" :items="levels" class="w-full" />
          </UFormField>
          <UFormField
            v-if="form.level === 'department'"
            label="Departamenti"
            required
          >
            <USelect
              v-model="form.departmentId"
              :items="departments"
              class="w-full"
            />
            <p
              v-if="!overview.departments.length"
              class="mt-1 text-xs text-warning"
            >
              Ende nuk ka departamente të regjistruara.
            </p>
          </UFormField>
          <UFormField
            v-if="form.level === 'product'"
            label="Produkti / projekti"
            required
          >
            <USelect
              v-model="form.projectId"
              :items="projects"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Përgjegjësi" required>
            <USelect v-model="form.ownerId" :items="staff" class="w-full" />
          </UFormField>
          <UFormField label="Objektivi prind" hint="Opsionale">
            <USelect v-model="form.parentId" :items="parents" class="w-full" />
          </UFormField>
          <UFormField
            label="Besueshmëria (%)"
            hint="Vlerësim i menaxhmentit, jo progres"
          >
            <UInput
              v-model.number="form.confidence"
              type="number"
              min="0"
              max="100"
              class="w-full"
            />
          </UFormField>
        </div>
        <div class="flex justify-end gap-3">
          <UButton
            color="neutral"
            variant="ghost"
            label="Anulo"
            type="button"
            @click="open = false"
          />
          <UButton
            type="submit"
            :label="objective ? 'Ruaj ndryshimet' : 'Krijo objektivin'"
            :loading="saving"
          />
        </div>
      </form>
    </template>
  </UModal>
</template>
