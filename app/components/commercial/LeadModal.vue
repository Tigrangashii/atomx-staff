<script setup lang="ts">
import { LEAD_STAGES, type LeadStage } from "~~/shared/utils/commercial";
import { CURRENCIES, type Currency } from "~~/shared/utils/finance";
import type { CommercialData, Lead } from "~/types/commercial";

const props = defineProps<{ data: CommercialData; lead: Lead | null }>();
const emit = defineEmits<{ saved: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const form = reactive({
  name: "",
  contactName: "",
  email: "",
  phone: "",
  projectId: NONE,
  marketId: NONE,
  campaignId: NONE,
  ownerId: NONE,
  valueMonthly: undefined as number | undefined,
  currency: "EUR" as Currency,
  nextStep: "",
  nextStepOn: "",
});
const lostReason = ref("");
const saving = ref(false);
const errorMessage = ref("");
const options = (list: { id: string; name: string }[], none: string) => [
  { value: NONE, label: none },
  ...list.map((x) => ({ value: x.id, label: x.name })),
];
const owners = computed(() =>
  options(
    props.data.staff.map((s) => ({ id: s.id, name: s.full_name || "Pa emër" })),
    "Askush",
  ),
);
const stages = computed(() =>
  (Object.entries(LEAD_STAGES) as [LeadStage, string][]).filter(
    ([key]) => key !== props.lead?.stage,
  ),
);

watch(
  () => (open.value ? (props.lead?.id ?? "new") : null),
  (id) => {
    if (!id) return;
    const l = props.lead;
    errorMessage.value = "";
    lostReason.value = "";
    Object.assign(form, {
      name: l?.name || "",
      contactName: l?.contact_name || "",
      email: l?.email || "",
      phone: l?.phone || "",
      projectId: l?.project_id || NONE,
      marketId: l?.market_id || NONE,
      campaignId: l?.campaign_id || NONE,
      ownerId: l?.owner_id || NONE,
      valueMonthly: l?.value_monthly ?? undefined,
      currency: l?.currency || "EUR",
      nextStep: l?.next_step || "",
      nextStepOn: l?.next_step_on || "",
    });
  },
);
const orNull = (v: string) => (v === NONE ? null : v);
const body = () => ({
  ...form,
  projectId: orNull(form.projectId),
  marketId: orNull(form.marketId),
  campaignId: orNull(form.campaignId),
  ownerId: orNull(form.ownerId),
  valueMonthly:
    typeof form.valueMonthly === "number" ? form.valueMonthly : null,
  revision: props.lead?.revision,
});

async function run(action: () => Promise<unknown>, message: string) {
  saving.value = true;
  errorMessage.value = "";
  try {
    await action();
    open.value = false;
    emit("saved", message);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Nuk u ruajt.");
  } finally {
    saving.value = false;
  }
}
const save = () =>
  run(
    () =>
      $fetch(
        props.lead
          ? `/api/commercial/leads/${props.lead.id}`
          : "/api/commercial/leads",
        { method: props.lead ? "PATCH" : "POST", body: body() },
      ),
    "Kontakti u ruajt.",
  );
function move(stage: LeadStage) {
  if (stage === "lost" && lostReason.value.trim().length < 3) {
    errorMessage.value = "Shkruaj pse u humb.";
    return;
  }
  run(
    () =>
      $fetch(`/api/commercial/leads/${props.lead!.id}/stage`, {
        method: "PATCH",
        body: {
          stage,
          reason: lostReason.value,
          revision: props.lead!.revision,
        },
      }),
    stage === "won" ? "U fitua! Klienti u krijua." : "Faza u ndryshua.",
  );
}
</script>

<template>
  <UModal
    v-model:open="open"
    :title="lead ? lead.name : 'Kontakt i ri'"
    :description="
      lead
        ? `Faza: ${LEAD_STAGES[lead.stage]}`
        : 'Dikush që ka treguar interes.'
    "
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
        <section
          v-if="lead && lead.stage !== 'won'"
          class="space-y-2 rounded-lg border border-default p-3"
        >
          <p class="text-sm font-medium">Kaloje te faza:</p>
          <div class="flex flex-wrap gap-2">
            <UButton
              v-for="[key, label] in stages"
              :key="key"
              type="button"
              size="sm"
              :variant="key === 'won' ? 'solid' : 'outline'"
              :color="
                key === 'won' ? 'success' : key === 'lost' ? 'error' : 'primary'
              "
              :label="label"
              :disabled="saving"
              @click="move(key)"
            />
          </div>
          <UInput
            v-model="lostReason"
            class="w-full"
            placeholder="Pse u humb? (vetëm për 'Humbur')"
            :maxlength="1000"
          />
        </section>
        <p v-if="lead?.lost_reason" class="text-sm text-error">
          Humbur sepse: {{ lead.lost_reason }}
        </p>
        <div class="grid gap-3 sm:grid-cols-2">
          <UFormField label="Firma ose personi" required class="sm:col-span-2">
            <UInput v-model="form.name" class="w-full" :maxlength="160" />
          </UFormField>
          <UFormField label="Personi kontaktues">
            <UInput v-model="form.contactName" class="w-full" />
          </UFormField>
          <UFormField label="Email">
            <UInput v-model="form.email" type="email" class="w-full" />
          </UFormField>
          <UFormField label="Telefoni">
            <UInput v-model="form.phone" class="w-full" />
          </UFormField>
          <UFormField label="Produkti">
            <USelect
              v-model="form.projectId"
              :items="options(data.projects, 'Pa produkt')"
              class="w-full"
            />
          </UFormField>
          <UFormField label="Tregu">
            <USelect
              v-model="form.marketId"
              :items="options(data.markets, 'Pa treg')"
              class="w-full"
            />
          </UFormField>
          <UFormField v-if="data.canManage" label="Erdhi nga fushata">
            <USelect
              v-model="form.campaignId"
              :items="options(data.campaigns, 'Asnjë')"
              class="w-full"
            />
          </UFormField>
          <UFormField v-if="data.canManage" label="Kush merret me të">
            <USelect v-model="form.ownerId" :items="owners" class="w-full" />
          </UFormField>
          <UFormField label="Vlera e pritshme në muaj">
            <div class="flex gap-2">
              <UInput
                v-model.number="form.valueMonthly"
                type="number"
                min="0"
                step="0.01"
                class="flex-1"
              />
              <USelect
                v-model="form.currency"
                :items="CURRENCIES.map((c) => ({ value: c, label: c }))"
                class="w-24"
                aria-label="Monedha"
              />
            </div>
          </UFormField>
          <UFormField label="Hapi i radhës" class="sm:col-span-2">
            <UInput v-model="form.nextStep" class="w-full" :maxlength="500" />
          </UFormField>
          <UFormField label="Kur">
            <UInput v-model="form.nextStepOn" type="date" class="w-full" />
          </UFormField>
        </div>
        <div class="flex justify-end gap-3">
          <UButton
            color="neutral"
            variant="ghost"
            label="Mbyll"
            type="button"
            @click="open = false"
          />
          <UButton type="submit" label="Ruaj" :loading="saving" />
        </div>
      </form>
    </template>
  </UModal>
</template>
