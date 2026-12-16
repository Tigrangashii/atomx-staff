<script setup lang="ts">
import {
  RISK_CATEGORIES,
  riskLevel,
  RISK_LEVELS,
} from "~~/shared/utils/management";
import type { Register, Risk } from "~/types/governance";

const props = defineProps<{
  data: Register;
  risk: Risk | null;
  /** Values for a new risk, e.g. a proposal from the AI. */
  prefill?: Partial<Risk> | null;
}>();
const emit = defineEmits<{ saved: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const form = reactive({
  title: "",
  category: "technical",
  description: "",
  projectId: NONE,
  ownerId: "",
  probability: "3",
  impact: "3",
  mitigation: "",
  reviewOn: "",
});
const saving = ref(false);
const errorMessage = ref("");
const scale = [1, 2, 3, 4, 5].map((n) => ({
  value: String(n),
  label: String(n),
}));
const level = computed(() =>
  riskLevel(Number(form.probability), Number(form.impact)),
);
const owners = computed(() =>
  props.data.staff.length
    ? props.data.staff.map((s) => ({
        value: s.id,
        label: s.full_name || "Pa emër",
      }))
    : [
        {
          value: props.risk?.owner_id || props.data.actorId,
          label: props.data.people[props.risk?.owner_id || ""] || "Unë",
        },
      ],
);
watch(
  () => (open.value ? (props.risk?.id ?? "new") : null),
  (id) => {
    if (!id) return;
    const r = props.risk ?? props.prefill;
    errorMessage.value = "";
    Object.assign(form, {
      title: r?.title || "",
      category: r?.category || "technical",
      description: r?.description || "",
      projectId: r?.project_id || NONE,
      ownerId: props.risk?.owner_id || props.data.actorId,
      probability: String(r?.probability || 3),
      impact: String(r?.impact || 3),
      mitigation: r?.mitigation || "",
      reviewOn: props.risk?.review_on || "",
    });
  },
);
async function save() {
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch("/api/governance/save", {
      method: "POST",
      body: {
        ...form,
        action: "risk",
        id: props.risk?.id,
        revision: props.risk?.revision,
        probability: Number(form.probability),
        impact: Number(form.impact),
        projectId: form.projectId === NONE ? null : form.projectId,
      },
    });
    open.value = false;
    emit("saved", "Rreziku u ruajt.");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Rreziku nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    :title="risk ? 'Edito rrezikun' : 'Rrezik i ri'"
    description="Diçka që mund të shkojë keq."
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
        <UFormField label="Çfarë mund të shkojë keq?" required>
          <UInput v-model="form.title" class="w-full" :maxlength="200" />
        </UFormField>
        <UFormField label="Përshkrimi">
          <UTextarea v-model="form.description" :rows="2" class="w-full" />
        </UFormField>
        <div class="grid gap-3 sm:grid-cols-3">
          <UFormField label="Kategoria">
            <USelect
              v-model="form.category"
              :items="
                Object.entries(RISK_CATEGORIES).map(([value, label]) => ({
                  value,
                  label,
                }))
              "
              class="w-full"
            />
          </UFormField>
          <UFormField label="Gjasa (1–5)">
            <USelect v-model="form.probability" :items="scale" class="w-full" />
          </UFormField>
          <UFormField label="Ndikimi (1–5)">
            <USelect v-model="form.impact" :items="scale" class="w-full" />
          </UFormField>
          <UFormField label="Projekti">
            <USelect
              v-model="form.projectId"
              :items="[
                { value: NONE, label: 'Kompania' },
                ...data.projects.map((p) => ({ value: p.id, label: p.name })),
              ]"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Përgjegjësi" required>
            <USelect
              v-model="form.ownerId"
              :items="owners"
              class="w-full"
              :disabled="!data.staff.length"
            />
          </UFormField>
          <UFormField label="Rishikohet më">
            <UInput v-model="form.reviewOn" type="date" class="w-full" />
          </UFormField>
        </div>
        <p class="text-sm">
          Ashpërsia:
          <strong :class="level.level === 'critical' ? 'text-error' : ''">
            {{ level.score }} / 25 · {{ RISK_LEVELS[level.level] }}
          </strong>
          <span v-if="level.level === 'critical'" class="text-muted">
            (Drejtori njoftohet)
          </span>
        </p>
        <UFormField label="Çfarë po bëjmë për ta shmangur?">
          <UTextarea v-model="form.mitigation" :rows="3" class="w-full" />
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
