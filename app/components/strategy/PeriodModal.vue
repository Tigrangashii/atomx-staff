<script setup lang="ts">
import { PERIOD_KINDS, type StrategyPeriod } from "~~/shared/utils/okr";

const props = defineProps<{ periods: StrategyPeriod[] }>();
const emit = defineEmits<{ saved: [id: string] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const form = reactive({
  kind: "quarter",
  label: "",
  startsOn: "",
  endsOn: "",
  parentId: NONE,
});
const saving = ref(false);
const errorMessage = ref("");
const kinds = Object.entries(PERIOD_KINDS).map(([value, label]) => ({
  value,
  label,
}));
const rank: Record<string, number> = { annual: 3, quarter: 2, month: 1 };
const parentOptions = computed(() => [
  { value: NONE, label: "Pa periudhë prind" },
  ...props.periods
    .filter((p) => rank[p.kind]! > rank[form.kind]!)
    .map((p) => ({
      value: p.id,
      label: `${p.label} (${PERIOD_KINDS[p.kind]})`,
    })),
]);
watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  Object.assign(form, {
    kind: "quarter",
    label: "",
    startsOn: "",
    endsOn: "",
    parentId: NONE,
  });
});
watch(
  () => form.kind,
  () => {
    if (!parentOptions.value.some((o) => o.value === form.parentId))
      form.parentId = NONE;
  },
);
async function save() {
  saving.value = true;
  errorMessage.value = "";
  try {
    const period = await $fetch<{ id: string }>("/api/strategy/periods", {
      method: "POST",
      body: {
        ...form,
        parentId: form.parentId === NONE ? null : form.parentId,
      },
    });
    open.value = false;
    emit("saved", period.id);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Periudha nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Periudhë e re strategjike"
    description="P.sh. viti 2027, tremujori Q1 2027 ose muaji Janar 2027."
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
          <UFormField label="Lloji" required>
            <USelect v-model="form.kind" :items="kinds" class="w-full" />
          </UFormField>
          <UFormField label="Emri" required>
            <UInput
              v-model="form.label"
              class="w-full"
              placeholder="p.sh. Q1 2027"
              :maxlength="120"
            />
          </UFormField>
          <UFormField label="Fillon më" required>
            <UInput v-model="form.startsOn" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Mbaron më" required>
            <UInput v-model="form.endsOn" type="date" class="w-full" />
          </UFormField>
        </div>
        <UFormField label="Periudha prind" hint="Opsionale">
          <USelect
            v-model="form.parentId"
            :items="parentOptions"
            class="w-full"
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
          <UButton type="submit" label="Krijo periudhën" :loading="saving" />
        </div>
      </form>
    </template>
  </UModal>
</template>
