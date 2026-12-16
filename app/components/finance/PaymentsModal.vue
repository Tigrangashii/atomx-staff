<script setup lang="ts">
import { formatMoney } from "~~/shared/utils/finance";
import { formatDateSq } from "~~/shared/utils/okr";
import type { FinanceEntry } from "~/types/finance";

/** Part payments of one invoice: what arrived, what is left. */
const props = defineProps<{ entry: FinanceEntry | null; today: string }>();
const emit = defineEmits<{ saved: [message: string] }>();
const open = defineModel<boolean>("open", { default: false });
const form = reactive({ amount: "", paidOn: "", note: "" });
const removing = ref<string | null>(null);
const reason = ref("");
const saving = ref(false);
const errorMessage = ref("");

const paid = computed(
  () =>
    (props.entry?.payments || []).reduce(
      (n, p) => n + Math.round(Number(p.amount) * 100),
      0,
    ) / 100,
);
const left = computed(
  () => Math.round(((props.entry?.amount || 0) - paid.value) * 100) / 100,
);
const share = computed(() =>
  props.entry ? Math.min(100, (paid.value / props.entry.amount) * 100) : 0,
);
const money = (v: number) => formatMoney(v, props.entry?.currency || "EUR");

watch(open, (value) => {
  if (!value) return;
  errorMessage.value = "";
  removing.value = null;
  Object.assign(form, { amount: "", paidOn: props.today, note: "" });
});

async function send(
  url: string,
  method: "POST" | "DELETE",
  body: Record<string, unknown>,
  message: string,
) {
  saving.value = true;
  errorMessage.value = "";
  try {
    await $fetch(url, { method, body });
    emit("saved", message);
    return true;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Pagesa nuk u ruajt.");
    return false;
  } finally {
    saving.value = false;
  }
}
async function add() {
  if (!props.entry) return;
  const ok = await send(
    `/api/finance/entries/${props.entry.id}/payments`,
    "POST",
    {
      amount: Number(form.amount),
      paidOn: form.paidOn,
      note: form.note,
      revision: props.entry.revision,
    },
    "Pagesa u regjistrua.",
  );
  if (ok) Object.assign(form, { amount: "", note: "" });
}
async function remove() {
  const ok = await send(
    `/api/finance/payments/${removing.value}`,
    "DELETE",
    { reason: reason.value },
    "Pagesa u hoq.",
  );
  if (ok) removing.value = null;
}
</script>

<template>
  <UModal v-model:open="open" title="Pagesat e faturës">
    <template #body>
      <div v-if="entry" class="space-y-5">
        <div class="space-y-2">
          <p class="font-medium text-highlighted">{{ entry.description }}</p>
          <div class="h-2 overflow-hidden rounded-full bg-elevated">
            <div
              class="h-full rounded-full bg-success"
              :style="{ width: `${share}%` }"
            />
          </div>
          <dl class="grid grid-cols-3 gap-2 text-sm">
            <div>
              <dt class="text-xs text-muted">Fatura</dt>
              <dd>{{ money(entry.amount) }}</dd>
            </div>
            <div>
              <dt class="text-xs text-muted">Paguar</dt>
              <dd class="text-success">
                {{ money(entry.stage === "paid" ? entry.amount : paid) }}
              </dd>
            </div>
            <div>
              <dt class="text-xs text-muted">Mbetur</dt>
              <dd class="font-semibold">
                {{ money(entry.stage === "paid" ? 0 : left) }}
              </dd>
            </div>
          </dl>
        </div>

        <UAlert
          v-if="errorMessage"
          color="error"
          variant="subtle"
          :description="errorMessage"
        />

        <ul v-if="entry.payments?.length" class="divide-y divide-default">
          <li v-for="p in entry.payments" :key="p.id" class="py-2 text-sm">
            <div class="flex items-center gap-3">
              <span class="min-w-0 flex-1">
                {{ formatDateSq(p.paid_on) }}
                <span v-if="p.note" class="text-muted">· {{ p.note }}</span>
              </span>
              <strong>{{ money(Number(p.amount)) }}</strong>
              <UButton
                size="xs"
                variant="ghost"
                color="error"
                icon="i-lucide-trash-2"
                aria-label="Hiq pagesën"
                @click="
                  removing = p.id!;
                  reason = '';
                "
              />
            </div>
            <form
              v-if="removing === p.id"
              class="mt-2 flex gap-2"
              @submit.prevent="remove"
            >
              <UInput
                v-model="reason"
                class="flex-1"
                :maxlength="1000"
                placeholder="Pse po e heq?"
              />
              <UButton
                type="submit"
                color="error"
                label="Hiqe"
                :loading="saving"
                :disabled="reason.trim().length < 3"
              />
            </form>
          </li>
        </ul>

        <form
          v-if="entry.stage === 'invoiced'"
          class="space-y-3 rounded-xl border border-default p-4"
          @submit.prevent="add"
        >
          <p class="font-medium text-highlighted">Shto pagesë</p>
          <div class="grid gap-3 sm:grid-cols-2">
            <UFormField :label="`Shuma (${entry.currency})`" required>
              <UInput
                v-model="form.amount"
                type="number"
                step="0.01"
                min="0.01"
                :max="left"
                class="w-full"
              />
            </UFormField>
            <UFormField label="Data" required>
              <UInput
                v-model="form.paidOn"
                type="date"
                :max="today"
                class="w-full"
              />
            </UFormField>
          </div>
          <UFormField label="Shënim (opsional)">
            <UInput v-model="form.note" class="w-full" :maxlength="300" />
          </UFormField>
          <div class="flex justify-end">
            <UButton
              type="submit"
              label="Shto pagesën"
              :loading="saving"
              :disabled="!(Number(form.amount) > 0)"
            />
          </div>
        </form>
        <p v-else-if="entry.stage === 'paid'" class="text-sm text-success">
          Fatura është paguar e tëra.
        </p>
      </div>
    </template>
  </UModal>
</template>
