<script setup lang="ts">
import { formatMoney } from "~~/shared/utils/finance";
import { formatDateSq } from "~~/shared/utils/okr";
import type { CommercialData } from "~/types/commercial";

const props = defineProps<{ data: CommercialData }>();
const emit = defineEmits<{ saved: [message: string] }>();
const errorMessage = ref("");
useFeedbackToast(null, errorMessage);
const choice = reactive<Record<string, string>>({});
const busy = ref(false);

const planName = (id: string) => {
  const plan = props.data.plans.find((p) => p.id === id);
  if (!plan) return "—";
  const product = props.data.projects.find((p) => p.id === plan.project_id);
  return `${product?.name || ""} · ${plan.name}`;
};
const planOptions = computed(() =>
  props.data.plans
    .filter((p) => p.active)
    .map((p) => ({
      value: p.id,
      label: `${planName(p.id)} (${formatMoney(p.price_monthly, p.currency)})`,
    })),
);
const marketName = (id: string | null) =>
  props.data.markets.find((m) => m.id === id)?.name || "Pa treg";

async function subscribe(customerId: string) {
  busy.value = true;
  errorMessage.value = "";
  try {
    await $fetch("/api/commercial/setup", {
      method: "POST",
      body: {
        type: "subscription",
        customerId,
        planId: choice[customerId],
        startedOn: props.data.today,
      },
    });
    emit("saved", "Abonimi filloi.");
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Abonimi nuk u ruajt.");
  } finally {
    busy.value = false;
  }
}

const ending = reactive({ open: false, id: "", name: "" });
async function end(reason: string) {
  await $fetch(`/api/commercial/subscriptions/${ending.id}`, {
    method: "PATCH",
    body: { endedOn: props.data.today, reason },
  });
  emit("saved", "Abonimi u mbyll.");
}
</script>

<template>
  <UCard v-if="!data.customers.length" class="hr-card">
    <HrEmptyState
      icon="i-lucide-users"
      title="Ende pa klientë"
      description="Klienti krijohet vetë kur një kontakt kalon te 'Fituar'."
    />
  </UCard>
  <UCard v-else class="hr-card" :ui="{ body: 'p-0 sm:p-0' }">
    <ul class="divide-y divide-default">
      <li v-for="c in data.customers" :key="c.id" class="space-y-2 p-4">
        <div class="flex flex-wrap items-baseline justify-between gap-2">
          <p class="font-medium text-highlighted">{{ c.name }}</p>
          <p class="text-xs text-muted">
            {{ marketName(c.market_id) }} · klient që nga
            {{ formatDateSq(c.since) }}
          </p>
        </div>
        <div
          v-for="s in c.subscriptions"
          :key="s.id"
          class="flex flex-wrap items-center gap-2 text-sm"
        >
          <UBadge :color="s.ended_on ? 'neutral' : 'success'" variant="subtle">
            {{ s.ended_on ? "I mbyllur" : "Aktiv" }}
          </UBadge>
          <span class="min-w-0 flex-1">
            {{ planName(s.plan_id) }} ·
            {{ formatMoney(s.price_monthly, s.currency) }}/muaj
            <span v-if="s.ended_on" class="text-muted">
              · deri {{ formatDateSq(s.ended_on) }}: {{ s.end_reason }}
            </span>
          </span>
          <UButton
            v-if="!s.ended_on"
            size="xs"
            color="error"
            variant="ghost"
            label="U largua"
            @click="
              Object.assign(ending, { open: true, id: s.id, name: c.name })
            "
          />
        </div>
        <div
          v-if="!c.subscriptions.some((s) => !s.ended_on) && planOptions.length"
          class="flex flex-wrap gap-2"
        >
          <USelect
            v-model="choice[c.id]"
            :items="planOptions"
            placeholder="Zgjidh planin"
            class="w-full sm:w-80"
            size="sm"
            :aria-label="`Plani për ${c.name}`"
          />
          <UButton
            size="sm"
            variant="outline"
            label="Fillo abonimin"
            :disabled="!choice[c.id] || busy"
            @click="subscribe(c.id)"
          />
        </div>
        <CommercialCustomerCare
          :customer-id="c.id"
          :items="c.items"
          @saved="(message) => emit('saved', message)"
        />
      </li>
    </ul>
    <StrategyReasonModal
      v-model:open="ending.open"
      :title="`Mbyll abonimin: ${ending.name}`"
      description="Klienti llogaritet si i larguar (churn)."
      confirm-label="Mbyll abonimin"
      confirm-color="error"
      :reason-required="true"
      reason-label="Pse u largua?"
      :submit="end"
    />
  </UCard>
</template>
