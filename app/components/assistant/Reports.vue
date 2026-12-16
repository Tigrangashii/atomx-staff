<script setup lang="ts">
import { todayInBudapest } from "~~/shared/utils/okr";
import { periodLabel } from "~~/shared/utils/roadmap";
import { reportSections } from "~~/shared/utils/report-sections";
import { previousMonth } from "~~/shared/utils/finance";

/** Daily summary (given), weekly report and monthly finance, all as text. */
const props = defineProps<{ daily: string }>();

type Kind = "day" | "week" | "month";
const kinds: { value: Kind; label: string }[] = [
  { value: "day", label: "Ditore" },
  { value: "week", label: "Javore" },
  { value: "month", label: "Mujore" },
];
const kind = ref<Kind>("day");
const current = todayInBudapest().slice(0, 7);
const month = ref(current);
const months = Array.from({ length: 12 }, (_, i) => {
  const key = i ? previousMonth(current, i) : current;
  return { value: key, label: periodLabel(key) };
});

const report = ref("");
const loading = ref(false);
const errorMessage = ref("");
const successMessage = ref("");
useFeedbackToast(successMessage, errorMessage);
const text = computed(() =>
  kind.value === "day" ? props.daily : report.value,
);

const parts = computed(() => reportSections(text.value));
/** An icon that hints at what the card is about. */
function iconFor(heading: string | null): string {
  const h = (heading || "").toLocaleLowerCase("sq-AL");
  if (h.includes("vëmendje") || h.includes("vonesë"))
    return "i-lucide-triangle-alert";
  if (h.includes("bllokuar")) return "i-lucide-octagon-pause";
  if (h.includes("përfunduara") || h.includes("arritur"))
    return "i-lucide-circle-check";
  if (h.includes("afatet")) return "i-lucide-calendar-clock";
  if (h.includes("rrezi")) return "i-lucide-shield-alert";
  if (h.includes("vendime")) return "i-lucide-gavel";
  if (h.includes("projekt")) return "i-lucide-folder-kanban";
  if (h.includes("objektiv")) return "i-lucide-target";
  return "i-lucide-wallet";
}

let latest = 0;
async function load() {
  if (kind.value === "day") return;
  const request = ++latest;
  loading.value = true;
  errorMessage.value = "";
  report.value = "";
  try {
    const result = await $fetch<{ text: string }>("/api/management/report", {
      query: { kind: kind.value, month: month.value },
    });
    // A slower earlier request must not overwrite a newer choice.
    if (request === latest) report.value = result.text;
  } catch (error) {
    if (request === latest)
      errorMessage.value = apiErrorMessage(error, "Raporti nuk u ngarkua.");
  } finally {
    if (request === latest) loading.value = false;
  }
}
watch([kind, month], load);

async function copy() {
  successMessage.value = "";
  try {
    await navigator.clipboard.writeText(text.value);
    successMessage.value = "Raporti u kopjua.";
  } catch {
    errorMessage.value = "Kopjimi nuk u lejua nga shfletuesi.";
  }
}
</script>

<template>
  <div class="space-y-4">
    <div class="flex flex-wrap items-center gap-2">
      <div
        class="flex gap-1 rounded-full border border-default p-1"
        role="group"
        aria-label="Lloji i raportit"
      >
        <UButton
          v-for="k in kinds"
          :key="k.value"
          size="sm"
          class="rounded-full"
          :variant="kind === k.value ? 'solid' : 'ghost'"
          :aria-pressed="kind === k.value"
          :label="k.label"
          @click="kind = k.value"
        />
      </div>
      <USelect
        v-if="kind === 'month'"
        v-model="month"
        :items="months"
        size="sm"
        class="w-44"
        aria-label="Muaji"
      />
      <UButton
        class="ml-auto"
        size="sm"
        color="neutral"
        variant="outline"
        icon="i-lucide-copy"
        label="Kopjo si tekst"
        :disabled="!text"
        @click="copy"
      />
    </div>

    <div aria-live="polite" class="space-y-4">
      <USkeleton v-if="loading && kind !== 'day'" class="h-64 w-full" />
      <UButton
        v-else-if="!text"
        variant="outline"
        label="Provo përsëri"
        @click="load"
      />
      <template v-else>
        <h2 class="text-lg font-semibold text-highlighted">
          {{ parts.title }}
        </h2>
        <div class="grid items-start gap-4 lg:grid-cols-2">
          <section
            v-for="(s, i) in parts.sections"
            :key="i"
            class="rounded-2xl border border-default bg-default p-5"
            :class="{ 'lg:col-span-2': i === 0 }"
          >
            <h3
              class="mb-3 flex items-center gap-2 font-semibold text-highlighted"
            >
              <span
                class="grid size-8 place-items-center rounded-lg bg-primary/10 text-primary"
              >
                <UIcon :name="iconFor(s.heading)" class="size-4" />
              </span>
              {{ s.heading || "Shifrat kryesore" }}
            </h3>
            <ul class="divide-y divide-default text-sm">
              <li v-for="(line, j) in s.lines" :key="j" class="py-2 leading-6">
                {{ line }}
              </li>
              <li v-if="!s.lines.length" class="py-2 text-muted">Asgjë.</li>
            </ul>
          </section>
        </div>
      </template>
    </div>
    <p class="text-xs text-muted">
      Ndërtohet nga të dhënat e regjistruara në këtë moment, pa AI.
      <NuxtLink to="/management" class="text-primary underline"
        >Hap panelin</NuxtLink
      >
    </p>
  </div>
</template>
