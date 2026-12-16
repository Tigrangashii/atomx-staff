<script setup lang="ts">
import { KR_DIRECTIONS, METRIC_KINDS } from "~~/shared/utils/okr";
import type {
  KeyResultView,
  ObjectiveView,
  StrategyOverview,
} from "~/types/strategy";

const props = defineProps<{
  overview: StrategyOverview;
  objective: ObjectiveView | null;
  keyResult: KeyResultView | null;
}>();
const emit = defineEmits<{ saved: [] }>();
const open = defineModel<boolean>("open", { default: false });
const form = reactive({
  title: "",
  ownerId: "",
  metricKind: "number",
  unit: "",
  currency: "EUR",
  direction: "increase",
  baseline: null as number | null,
  target: null as number | null,
  dueOn: "",
  weight: 1 as number | null,
  status: "active",
  reason: "",
});
const saving = ref(false);
const errorMessage = ref("");
const kinds = Object.entries(METRIC_KINDS).map(([value, label]) => ({
  value,
  label,
}));
const directions = Object.entries(KR_DIRECTIONS).map(([value, label]) => ({
  value,
  label,
}));
const currencies = ["EUR", "CHF", "USD"].map((value) => ({
  value,
  label: value,
}));
const statuses = [
  { value: "active", label: "Aktiv" },
  { value: "cancelled", label: "Anuluar" },
];
const staff = computed(() =>
  props.overview.staff.map((s) => ({
    value: s.id,
    label: s.full_name || "Pa emër",
  })),
);
const needsBaseline = computed(() =>
  ["increase", "decrease"].includes(form.direction),
);
const reasonRequired = computed(() => props.objective?.status === "active");
const hasVerified = computed(() =>
  Boolean(props.keyResult?.measurements.some((m) => m.status === "verified")),
);

watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  const k = props.keyResult;
  Object.assign(form, {
    title: k?.title || "",
    ownerId:
      k?.owner_id || props.objective?.owner_id || props.overview.actor.id,
    metricKind: k?.metric_kind || "number",
    unit: k?.unit || "",
    currency:
      k?.currency || props.overview.company?.reporting_currency || "EUR",
    direction: k?.direction || "increase",
    baseline: k?.baseline ?? null,
    target: k?.target ?? null,
    dueOn: k?.due_on || props.overview.period?.ends_on || "",
    weight: k?.weight ?? 1,
    status: k?.status || "active",
    reason: "",
  });
});

const num = (v: unknown) =>
  v === null || v === "" || v === undefined ? null : Number(v);

async function save() {
  if (num(form.target) === null) {
    errorMessage.value = "Vendos vlerën synim.";
    return;
  }
  if (needsBaseline.value && num(form.baseline) === null) {
    errorMessage.value = "Rritja ose ulja kërkon vlerën bazë.";
    return;
  }
  if (reasonRequired.value && form.reason.trim().length < 3) {
    errorMessage.value =
      "Objektivi është i aprovuar: shkruaj arsyen e ndryshimit.";
    return;
  }
  saving.value = true;
  errorMessage.value = "";
  const body = {
    objectiveId: props.objective?.id,
    title: form.title,
    ownerId: form.ownerId,
    metricKind: form.metricKind,
    unit: form.metricKind === "number" ? form.unit : null,
    currency: form.metricKind === "currency" ? form.currency : null,
    direction: form.direction,
    baseline: needsBaseline.value ? num(form.baseline) : null,
    target: num(form.target),
    dueOn: form.dueOn || null,
    weight: num(form.weight) ?? 1,
    status: form.status,
    reason: form.reason,
    revision: props.keyResult?.revision,
  };
  try {
    if (props.keyResult)
      await $fetch(`/api/strategy/key-results/${props.keyResult.id}`, {
        method: "PATCH",
        body,
      });
    else await $fetch("/api/strategy/key-results", { method: "POST", body });
    open.value = false;
    emit("saved");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Key Result nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    :title="keyResult ? 'Edito Key Result' : 'Key Result i ri'"
    :description="objective ? `Objektivi: ${objective.title}` : undefined"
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
        <UFormField label="Rezultati i matshëm" required>
          <UInput
            v-model="form.title"
            class="w-full"
            :maxlength="200"
            placeholder="p.sh. Klientë që paguajnë në Zvicër"
          />
        </UFormField>
        <div class="grid gap-4 sm:grid-cols-2">
          <UFormField label="Lloji i metrikës" required>
            <USelect
              v-model="form.metricKind"
              :items="kinds"
              class="w-full"
              :disabled="hasVerified"
            />
          </UFormField>
          <UFormField
            v-if="form.metricKind === 'currency'"
            label="Monedha"
            required
          >
            <USelect
              v-model="form.currency"
              :items="currencies"
              class="w-full"
              :disabled="hasVerified"
            />
          </UFormField>
          <UFormField
            v-else-if="form.metricKind === 'number'"
            label="Njësia"
            hint="Opsionale"
          >
            <UInput
              v-model="form.unit"
              class="w-full"
              :maxlength="30"
              placeholder="p.sh. klientë"
            />
          </UFormField>
          <UFormField label="Drejtimi" required class="sm:col-span-2">
            <USelect
              v-model="form.direction"
              :items="directions"
              class="w-full"
              :disabled="hasVerified"
            />
          </UFormField>
          <UFormField v-if="needsBaseline" label="Vlera bazë" required>
            <UInput
              v-model.number="form.baseline"
              type="number"
              step="any"
              class="w-full"
              :disabled="hasVerified"
            />
          </UFormField>
          <UFormField :label="needsBaseline ? 'Synimi' : 'Pragu'" required>
            <UInput
              v-model.number="form.target"
              type="number"
              step="any"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Afati" hint="Opsionale">
            <UInput v-model="form.dueOn" type="date" class="w-full" />
          </UFormField>
          <UFormField label="Pesha" hint="Rëndësia relative">
            <UInput
              v-model.number="form.weight"
              type="number"
              min="0.01"
              max="100"
              step="any"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Përgjegjësi i matjes" required>
            <USelect v-model="form.ownerId" :items="staff" class="w-full" />
          </UFormField>
          <UFormField v-if="keyResult" label="Statusi">
            <USelect v-model="form.status" :items="statuses" class="w-full" />
          </UFormField>
        </div>
        <p v-if="hasVerified" class="text-xs text-muted">
          Ka matje të verifikuara: lloji, monedha, drejtimi dhe vlera bazë janë
          të kyçura.
        </p>
        <UFormField v-if="reasonRequired" label="Arsyeja e ndryshimit" required>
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
          <UButton
            type="submit"
            :label="keyResult ? 'Ruaj ndryshimet' : 'Shto Key Result'"
            :loading="saving"
          />
        </div>
      </form>
    </template>
  </UModal>
</template>
