<script setup lang="ts">
import { formatDateSq } from "~~/shared/utils/okr";
import type { CustomerItem } from "~/types/commercial";

const props = defineProps<{ customerId: string; items: CustomerItem[] }>();
const emit = defineEmits<{ saved: [message: string] }>();

const errorMessage = ref("");
useFeedbackToast(null, errorMessage);
const busy = ref(false);
const support = ref("");
const feedback = ref("");
const rating = ref("5");

const of = (kind: CustomerItem["kind"]) =>
  props.items.filter((i) => i.kind === kind);
const onboarding = computed(() => of("onboarding"));
const requests = computed(() => of("support"));
const opinions = computed(() => of("feedback"));
const summary = computed(() => {
  const parts = [];
  if (onboarding.value.length)
    parts.push(
      `Onboarding ${onboarding.value.filter((i) => i.done).length}/${onboarding.value.length}`,
    );
  const open = requests.value.filter((i) => !i.done).length;
  if (open) parts.push(`${open} kërkesa të hapura`);
  const rated = opinions.value.filter((i) => i.rating !== null);
  if (rated.length)
    parts.push(
      `Vlerësimi ${(rated.reduce((s, i) => s + i.rating!, 0) / rated.length).toFixed(1)}/5`,
    );
  return parts.join(" · ") || "Onboarding, mbështetje dhe feedback";
});

async function run(action: () => Promise<unknown>, done: string) {
  busy.value = true;
  errorMessage.value = "";
  try {
    await action();
    emit("saved", done);
    return true;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Nuk u ruajt.");
    return false;
  } finally {
    busy.value = false;
  }
}
const add = (body: Record<string, unknown>, done: string) =>
  run(
    () =>
      $fetch("/api/commercial/care", {
        method: "POST",
        body: { customerId: props.customerId, ...body },
      }),
    done,
  );
const set = (id: string, done: boolean, resolution?: string) =>
  run(
    () =>
      $fetch(`/api/commercial/care/${id}`, {
        method: "PATCH",
        body: { done, resolution },
      }),
    "U përditësua.",
  );
async function addSupport() {
  if (await add({ kind: "support", title: support.value }, "Kërkesa u shtua."))
    support.value = "";
}
async function addFeedback() {
  const ok = await add(
    { kind: "feedback", title: feedback.value, rating: Number(rating.value) },
    "Feedback-u u ruajt.",
  );
  if (ok) feedback.value = "";
}
const resolving = reactive({ open: false, id: "", title: "" });
async function resolve(text: string) {
  await $fetch(`/api/commercial/care/${resolving.id}`, {
    method: "PATCH",
    body: { done: true, resolution: text },
  });
  emit("saved", "Kërkesa u zgjidh.");
}
const ratings = [1, 2, 3, 4, 5].map((n) => ({
  value: String(n),
  label: `${n}/5`,
}));
</script>

<template>
  <details class="text-sm">
    <summary class="cursor-pointer text-muted">{{ summary }}</summary>
    <div class="mt-3 space-y-4">
      <section class="space-y-2">
        <h4 class="font-semibold text-highlighted">Onboarding</h4>
        <UButton
          v-if="!onboarding.length"
          size="xs"
          variant="outline"
          label="Shto hapat standard"
          :disabled="busy"
          @click="add({ kind: 'onboarding' }, 'Hapat u shtuan.')"
        />
        <UCheckbox
          v-for="i in onboarding"
          :key="i.id"
          :model-value="i.done"
          :label="i.title"
          :disabled="busy"
          @update:model-value="(v) => set(i.id, v === true)"
        />
      </section>

      <section class="space-y-2">
        <h4 class="font-semibold text-highlighted">Mbështetja</h4>
        <div
          v-for="i in requests"
          :key="i.id"
          class="flex flex-wrap items-center gap-2"
        >
          <UBadge :color="i.done ? 'success' : 'warning'" variant="subtle">{{
            i.done ? "Zgjidhur" : "E hapur"
          }}</UBadge>
          <span class="min-w-0 flex-1">
            {{ i.title }}
            <span class="text-xs text-muted">
              · {{ formatDateSq(i.created_at.slice(0, 10)) }}
              <template v-if="i.resolution"> · {{ i.resolution }}</template>
            </span>
          </span>
          <UButton
            v-if="!i.done"
            size="xs"
            variant="outline"
            label="Zgjidh"
            @click="
              Object.assign(resolving, { open: true, id: i.id, title: i.title })
            "
          />
        </div>
        <form class="flex gap-2" @submit.prevent="addSupport">
          <UInput
            v-model="support"
            class="flex-1"
            size="sm"
            :maxlength="200"
            placeholder="Çfarë kërkon klienti?"
            aria-label="Kërkesë e re për mbështetje"
          />
          <UButton
            type="submit"
            size="sm"
            variant="outline"
            label="Shto"
            :disabled="support.trim().length < 2 || busy"
          />
        </form>
      </section>

      <section class="space-y-2">
        <h4 class="font-semibold text-highlighted">Feedback</h4>
        <p v-for="i in opinions" :key="i.id">
          <strong v-if="i.rating">{{ i.rating }}/5 · </strong>{{ i.title }}
          <span class="text-xs text-muted">
            · {{ formatDateSq(i.created_at.slice(0, 10)) }}</span
          >
        </p>
        <form class="flex gap-2" @submit.prevent="addFeedback">
          <UInput
            v-model="feedback"
            class="flex-1"
            size="sm"
            :maxlength="200"
            placeholder="Çfarë tha klienti?"
            aria-label="Feedback i ri"
          />
          <USelect
            v-model="rating"
            :items="ratings"
            size="sm"
            class="w-20"
            aria-label="Vlerësimi"
          />
          <UButton
            type="submit"
            size="sm"
            variant="outline"
            label="Ruaj"
            :disabled="feedback.trim().length < 2 || busy"
          />
        </form>
      </section>
    </div>
    <StrategyReasonModal
      v-model:open="resolving.open"
      :title="`Zgjidh: ${resolving.title}`"
      description="Shkruaj si u zgjidh kërkesa."
      confirm-label="Shëno si të zgjidhur"
      :reason-required="true"
      reason-label="Zgjidhja"
      :submit="resolve"
    />
  </details>
</template>
