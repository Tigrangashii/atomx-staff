<script setup lang="ts">
import {
  CURRENCIES,
  formatMoney,
  type Currency,
} from "~~/shared/utils/finance";
import { formatDateSq } from "~~/shared/utils/okr";
import type { FinanceData } from "~/types/finance";

const props = defineProps<{ data: FinanceData }>();
const emit = defineEmits<{ saved: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });
const COMPANY = "__company";
const currencies = CURRENCIES.map((c) => ({ value: c, label: c }));
const foreign = currencies.filter((c) => c.value !== "EUR");
const balance = reactive({
  amount: undefined as number | undefined,
  currency: "EUR" as Currency,
  date: "",
});
const rate = reactive({
  amount: undefined as number | undefined,
  currency: "CHF" as Currency,
  date: "",
});
const budget = reactive({
  amount: undefined as number | undefined,
  currency: "EUR" as Currency,
  projectId: COMPANY,
});
const busy = ref(false);
const errorMessage = ref("");
const targets = computed(() => [
  { value: COMPANY, label: "Shpenzimet e përbashkëta të kompanisë" },
  ...props.data.projects.map((p) => ({ value: p.id, label: p.name })),
]);
watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  balance.amount = undefined;
  balance.date = props.data.today;
  balance.currency = props.data.reporting;
  rate.amount = undefined;
  rate.date = props.data.today;
  budget.amount = undefined;
  budget.currency = props.data.reporting;
});
async function save(body: Record<string, unknown>, message: string) {
  if (typeof body.amount !== "number") {
    errorMessage.value = "Vendos vlerën.";
    return;
  }
  busy.value = true;
  errorMessage.value = "";
  try {
    await $fetch("/api/finance/settings", { method: "POST", body });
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
    title="Të dhënat bazë"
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
          <h3 class="font-semibold text-highlighted">Gjendja e llogarisë</h3>
          <p v-if="data.balance" class="text-muted">
            E fundit:
            {{ formatMoney(data.balance.amount, data.balance.currency) }} më
            {{ formatDateSq(data.balance.as_of) }}
          </p>
          <div class="flex flex-wrap gap-2">
            <UInput
              v-model.number="balance.amount"
              type="number"
              step="0.01"
              placeholder="Shuma"
              aria-label="Gjendja"
            />
            <USelect
              v-model="balance.currency"
              :items="currencies"
              class="w-24"
              aria-label="Monedha e gjendjes"
            />
            <UInput
              v-model="balance.date"
              type="date"
              :max="data.today"
              aria-label="Data e gjendjes"
            />
            <UButton
              variant="outline"
              label="Ruaj gjendjen"
              :loading="busy"
              @click="save({ type: 'balance', ...balance }, 'Gjendja u ruajt.')"
            />
          </div>
        </section>
        <section class="space-y-2">
          <h3 class="font-semibold text-highlighted">Kursi i këmbimit</h3>
          <p class="text-muted">Sa EUR vlen 1 njësi, nga data e zgjedhur.</p>
          <div class="flex flex-wrap gap-2">
            <USelect
              v-model="rate.currency"
              :items="foreign"
              class="w-24"
              aria-label="Monedha e kursit"
            />
            <UInput
              v-model.number="rate.amount"
              type="number"
              step="0.0001"
              min="0"
              placeholder="p.sh. 1.06"
              aria-label="Kursi në EUR"
            />
            <UInput
              v-model="rate.date"
              type="date"
              aria-label="Data e kursit"
            />
            <UButton
              variant="outline"
              label="Ruaj kursin"
              :loading="busy"
              @click="save({ type: 'rate', ...rate }, 'Kursi u ruajt.')"
            />
          </div>
          <ul v-if="data.rates.length" class="text-xs text-muted">
            <li
              v-for="r in data.rates.slice(0, 6)"
              :key="`${r.currency}-${r.rate_date}`"
            >
              1 {{ r.currency }} = {{ r.eur_per_unit }} EUR nga
              {{ formatDateSq(r.rate_date) }}
            </li>
          </ul>
        </section>
        <section class="space-y-2">
          <h3 class="font-semibold text-highlighted">
            Buxheti i kostove për {{ data.year }}
          </h3>
          <div class="flex flex-wrap gap-2">
            <USelect
              v-model="budget.projectId"
              :items="targets"
              class="w-64"
              aria-label="Për çfarë është buxheti"
            />
            <UInput
              v-model.number="budget.amount"
              type="number"
              step="0.01"
              min="0"
              placeholder="Buxheti"
              aria-label="Buxheti"
            />
            <USelect
              v-model="budget.currency"
              :items="currencies"
              class="w-24"
              aria-label="Monedha e buxhetit"
            />
            <UButton
              variant="outline"
              label="Ruaj buxhetin"
              :loading="busy"
              @click="
                save(
                  {
                    type: 'budget',
                    year: data.year,
                    ...budget,
                    projectId:
                      budget.projectId === COMPANY ? null : budget.projectId,
                  },
                  'Buxheti u ruajt.',
                )
              "
            />
          </div>
        </section>
      </div>
    </template>
  </UModal>
</template>
