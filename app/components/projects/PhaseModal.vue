<script setup lang="ts">
import type { LifecycleData, Phase } from "~/types/lifecycle";

const props = defineProps<{
  projectId: string;
  phase: Phase | null;
  owners: LifecycleData["owners"];
}>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const form = reactive({
  name: "",
  ownerId: NONE,
  plannedStart: "",
  plannedEnd: "",
  entryCriteria: "",
  exitCriteria: "",
  successCriteria: "",
  dependencies: "",
  risks: "",
  approvedBudget: null as number | null,
  actualCost: null as number | null,
  currency: "EUR",
});
const saving = ref(false);
const errorMessage = ref("");
const ownerOptions = computed(() => [
  { value: NONE, label: "Pa përgjegjës" },
  ...props.owners.map((o) => ({
    value: o.id,
    label: o.full_name || "Pa emër",
  })),
]);
const currencies = ["EUR", "CHF", "USD"].map((v) => ({ value: v, label: v }));
const criteria = [
  { key: "entryCriteria", label: "Kriteret e hyrjes" },
  { key: "exitCriteria", label: "Kriteret e daljes" },
  { key: "successCriteria", label: "Kriteret e matshme të suksesit" },
  { key: "dependencies", label: "Varësitë" },
  { key: "risks", label: "Rreziqet" },
] as const;

watch(open, (value) => {
  const p = props.phase;
  if (!value || !p) return;
  errorMessage.value = "";
  Object.assign(form, {
    name: p.name,
    ownerId: p.owner_id || NONE,
    plannedStart: p.planned_start || "",
    plannedEnd: p.planned_end || "",
    entryCriteria: p.entry_criteria || "",
    exitCriteria: p.exit_criteria || "",
    successCriteria: p.success_criteria || "",
    dependencies: p.dependencies || "",
    risks: p.risks || "",
    approvedBudget: p.finance?.approved_budget ?? null,
    actualCost: p.finance?.actual_cost ?? null,
    currency: p.finance?.currency || "EUR",
  });
});
const num = (v: unknown) =>
  v === null || v === "" || v === undefined ? null : Number(v);

async function save() {
  if (!props.phase) return;
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch(`/api/projects/${props.projectId}/phases/${props.phase.id}`, {
      method: "PATCH",
      body: {
        ...form,
        ownerId: form.ownerId === NONE ? null : form.ownerId,
        approvedBudget: num(form.approvedBudget),
        actualCost: num(form.actualCost),
        revision: props.phase.revision,
      },
    });
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Faza nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Edito fazën"
    :description="phase?.name"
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
        <div class="grid gap-4 sm:grid-cols-2">
          <UFormField label="Emri" required class="sm:col-span-2">
            <UInput v-model="form.name" class="w-full" :maxlength="160" />
          </UFormField>
          <UFormField
            label="Përgjegjësi"
            class="sm:col-span-2"
            help="Vetëm anëtarët e projektit, HR dhe Drejtori."
          >
            <USelect
              v-model="form.ownerId"
              :items="ownerOptions"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Fillimi i planifikuar">
            <UInput v-model="form.plannedStart" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Mbarimi i planifikuar">
            <UInput v-model="form.plannedEnd" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Buxheti i aprovuar" hint="Bosh = i panjohur">
            <UInput
              v-model="form.approvedBudget"
              type="number"
              min="0"
              step="0.01"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Kostoja aktuale" hint="Bosh = e panjohur">
            <UInput
              v-model="form.actualCost"
              type="number"
              min="0"
              step="0.01"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Monedha" help="Shumat i sheh vetëm Drejtori.">
            <USelect
              v-model="form.currency"
              :items="currencies"
              class="w-full"
            />
          </UFormField>
        </div>
        <UFormField v-for="c in criteria" :key="c.key" :label="c.label">
          <UTextarea
            v-model="form[c.key]"
            :rows="2"
            class="w-full"
            :maxlength="2000"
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
          <UButton type="submit" label="Ruaj fazën" :loading="saving" />
        </div>
      </form>
    </template>
  </UModal>
</template>
