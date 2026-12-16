<script setup lang="ts">
import { CHANNELS } from "~~/shared/utils/commercial";
import { CURRENCIES, type Currency } from "~~/shared/utils/finance";
import type { CommercialData } from "~/types/commercial";

const props = defineProps<{ data: CommercialData }>();
const emit = defineEmits<{ saved: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });
const NONE = "__none";
const market = ref("");
const plan = reactive({
  name: "",
  projectId: undefined as string | undefined,
  price: undefined as number | undefined,
  currency: "EUR" as Currency,
});
const campaign = reactive({
  name: "",
  channel: "social",
  marketId: NONE,
  startsOn: "",
  spend: undefined as number | undefined,
  currency: "EUR" as Currency,
});
const busy = ref(false);
const errorMessage = ref("");
const currencies = CURRENCIES.map((c) => ({ value: c, label: c }));
watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  campaign.startsOn = props.data.today;
});
async function save(body: Record<string, unknown>, message: string) {
  busy.value = true;
  errorMessage.value = "";
  try {
    await $fetch("/api/commercial/setup", { method: "POST", body });
    market.value = "";
    plan.name = "";
    campaign.name = "";
    emit("saved", message);
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Nuk u ruajt.");
  } finally {
    busy.value = false;
  }
}
</script>

<template>
  <UModal
    v-model:open="open"
    title="Tregjet, planet dhe fushatat"
    :ui="{ content: 'sm:max-w-2xl' }"
  >
    <template #body>
      <div class="space-y-6 text-sm">
        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />
        <section class="space-y-2">
          <h3 class="font-semibold text-highlighted">Treg i ri</h3>
          <div class="flex gap-2">
            <UInput
              v-model="market"
              class="flex-1"
              placeholder="p.sh. Zvicër"
              aria-label="Emri i tregut"
            />
            <UButton
              variant="outline"
              label="Shto"
              :disabled="market.trim().length < 2 || busy"
              @click="save({ type: 'market', name: market }, 'Tregu u shtua.')"
            />
          </div>
        </section>
        <section class="space-y-2">
          <h3 class="font-semibold text-highlighted">Plan i ri me çmim</h3>
          <div class="grid gap-2 sm:grid-cols-2">
            <UInput
              v-model="plan.name"
              placeholder="Emri, p.sh. Pro"
              aria-label="Emri i planit"
            />
            <USelect
              v-model="plan.projectId"
              :items="
                data.projects.map((p) => ({ value: p.id, label: p.name }))
              "
              placeholder="Produkti"
              aria-label="Produkti"
            />
            <UInput
              v-model.number="plan.price"
              type="number"
              min="0.01"
              step="0.01"
              placeholder="Çmimi në muaj"
              aria-label="Çmimi në muaj"
            />
            <USelect
              v-model="plan.currency"
              :items="currencies"
              aria-label="Monedha"
            />
          </div>
          <UButton
            variant="outline"
            label="Shto planin"
            :disabled="!plan.projectId || !plan.price || busy"
            @click="save({ type: 'plan', ...plan }, 'Plani u shtua.')"
          />
        </section>
        <section class="space-y-2">
          <h3 class="font-semibold text-highlighted">Fushatë e re</h3>
          <div class="grid gap-2 sm:grid-cols-2">
            <UInput
              v-model="campaign.name"
              placeholder="Emri i fushatës"
              aria-label="Emri i fushatës"
            />
            <USelect
              v-model="campaign.channel"
              :items="
                Object.entries(CHANNELS).map(([value, label]) => ({
                  value,
                  label,
                }))
              "
              aria-label="Kanali"
            />
            <USelect
              v-model="campaign.marketId"
              :items="[
                { value: NONE, label: 'Pa treg' },
                ...data.markets.map((m) => ({ value: m.id, label: m.name })),
              ]"
              aria-label="Tregu"
            />
            <UInput
              v-model="campaign.startsOn"
              type="date"
              aria-label="Fillon më"
            />
            <UInput
              v-model.number="campaign.spend"
              type="number"
              min="0"
              step="0.01"
              placeholder="Shpenzimi"
              aria-label="Shpenzimi"
            />
            <USelect
              v-model="campaign.currency"
              :items="currencies"
              aria-label="Monedha e fushatës"
            />
          </div>
          <UButton
            variant="outline"
            label="Shto fushatën"
            :disabled="campaign.name.trim().length < 2 || busy"
            @click="
              save(
                {
                  type: 'campaign',
                  ...campaign,
                  marketId:
                    campaign.marketId === NONE ? null : campaign.marketId,
                  spend:
                    typeof campaign.spend === 'number' ? campaign.spend : null,
                },
                'Fushata u shtua.',
              )
            "
          />
        </section>
      </div>
    </template>
  </UModal>
</template>
