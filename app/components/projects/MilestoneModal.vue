<script setup lang="ts">
import type { Milestone, RoadmapData } from "~/types/roadmap";

const props = defineProps<{
  projectId: string;
  data: RoadmapData;
  milestone: Milestone | null;
}>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const form = reactive({
  title: "",
  description: "",
  plannedDate: "",
  ownerId: NONE,
  phaseId: NONE,
  dependsOn: [] as string[],
  reason: "",
});
const saving = ref(false);
const errorMessage = ref("");
const approved = computed(() => props.data.baselines.length > 0);
const ownerOptions = computed(() => [
  { value: NONE, label: "Pa përgjegjës" },
  ...props.data.owners.map((o) => ({
    value: o.id,
    label: o.full_name || "Pa emër",
  })),
]);
const phaseOptions = computed(() => [
  { value: NONE, label: "Pa fazë" },
  ...props.data.phases.map((p) => ({
    value: p.id,
    label: `${p.position}. ${p.name}`,
  })),
]);
const candidates = computed(() =>
  props.data.milestones.filter(
    (m) => m.id !== props.milestone?.id && m.status !== "cancelled",
  ),
);

watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  const m = props.milestone;
  Object.assign(form, {
    title: m?.title || "",
    description: m?.description || "",
    plannedDate: m?.planned_date || "",
    ownerId: m?.owner_id || NONE,
    phaseId: m?.phase_id || NONE,
    dependsOn: [...(m?.dependsOn || [])],
    reason: "",
  });
});
function toggle(id: string, on: boolean) {
  form.dependsOn = on
    ? [...form.dependsOn, id]
    : form.dependsOn.filter((d) => d !== id);
}

async function save() {
  saving.value = true;
  errorMessage.value = "";
  const base = `/api/projects/${props.projectId}/milestones`;
  try {
    await $fetch(props.milestone ? `${base}/${props.milestone.id}` : base, {
      method: props.milestone ? "PATCH" : "POST",
      body: {
        ...form,
        ownerId: form.ownerId === NONE ? null : form.ownerId,
        phaseId: form.phaseId === NONE ? null : form.phaseId,
        revision: props.milestone?.revision,
      },
    });
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Milestone nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    :title="milestone ? 'Edito milestone' : 'Milestone i ri'"
    description="Një pikë e matshme e arritjes me datë."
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
          <UInput v-model="form.title" class="w-full" :maxlength="200" />
        </UFormField>
        <UFormField label="Përshkrimi">
          <UTextarea
            v-model="form.description"
            :rows="2"
            class="w-full"
            :maxlength="2000"
          />
        </UFormField>
        <div class="grid gap-4 sm:grid-cols-3">
          <UFormField label="Data e planifikuar" hint="Bosh = pa datë">
            <UInput
              v-model="form.plannedDate"
              type="date"
              class="w-full"
              :disabled="milestone?.status === 'completed'"
            />
          </UFormField>
          <UFormField label="Përgjegjësi">
            <USelect
              v-model="form.ownerId"
              :items="ownerOptions"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Faza">
            <USelect
              v-model="form.phaseId"
              :items="phaseOptions"
              class="w-full"
            />
          </UFormField>
        </div>
        <fieldset v-if="candidates.length">
          <legend class="mb-1 text-sm font-medium">Varet nga</legend>
          <div
            class="max-h-40 space-y-1 overflow-y-auto rounded-lg border border-default p-2"
          >
            <UCheckbox
              v-for="c in candidates"
              :key="c.id"
              :model-value="form.dependsOn.includes(c.id)"
              :label="c.title"
              @update:model-value="(v) => toggle(c.id, v === true)"
            />
          </div>
        </fieldset>
        <UFormField
          v-if="approved"
          label="Arsyeja e ndryshimit"
          help="Roadmap-i është i aprovuar. Duhet kur ndryshon data ose varësitë, ose shtohet milestone."
        >
          <UTextarea
            v-model="form.reason"
            :rows="2"
            class="w-full"
            :maxlength="1000"
          />
        </UFormField>
        <div class="flex justify-end gap-3">
          <UButton
            color="neutral"
            variant="ghost"
            label="Anulo"
            type="button"
            @click="open = false"
          />
          <UButton type="submit" label="Ruaj" :loading="saving" />
        </div>
      </form>
    </template>
  </UModal>
</template>
