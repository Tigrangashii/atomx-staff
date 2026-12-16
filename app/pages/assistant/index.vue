<script setup lang="ts">
import { briefing, type BriefingInput } from "~~/shared/utils/briefing";

definePageMeta({ middleware: ["auth", "permissions"] });

type Status = {
  ai: { configured: boolean };
};
const data = ref<BriefingInput | null>(null);
const status = ref<Status | null>(null);
const loading = ref(true);
const errorMessage = ref("");
useFeedbackToast(null, errorMessage);

async function load() {
  loading.value = !data.value;
  errorMessage.value = "";
  try {
    const [dashboard, integrations] = await Promise.all([
      $fetch("/api/management/dashboard"),
      $fetch("/api/assistant/status"),
    ]);
    data.value = dashboard as unknown as BriefingInput;
    status.value = integrations as unknown as Status;
  } catch (error) {
    errorMessage.value = apiErrorMessage(error, "Përmbledhja nuk u ngarkua.");
  } finally {
    loading.value = false;
  }
}
onMounted(load);

const text = computed(() => (data.value ? briefing(data.value) : ""));

const TABS = [
  { value: "ask", label: "Pyetje", icon: "i-lucide-message-circle" },
  { value: "reports", label: "Raportet", icon: "i-lucide-file-text" },
];
const tab = ref("ask");
</script>

<template>
  <section class="hr-page space-y-5">
    <HrPageHeader
      title="AXI"
      description="AtomX Intelligence. Shkruaj një pyetje për kompaninë, ose hap Raportet për të lexuar ditorin, javorin dhe mujorin."
      icon="i-lucide-sparkles"
    />

    <div v-if="loading" aria-busy="true">
      <USkeleton class="h-96 w-full" />
    </div>
    <UCard v-else-if="!data || !status" class="hr-card">
      <div class="flex justify-center py-6">
        <UButton label="Provo përsëri" @click="load" />
      </div>
    </UCard>

    <template v-else>
      <UTabs v-model="tab" :items="TABS" :content="false" variant="link" />
      <!-- v-show keeps the conversation while reading a report. -->
      <div v-show="tab === 'ask'">
        <AssistantAsk :configured="status.ai.configured" />
      </div>
      <div v-show="tab === 'reports'">
        <AssistantReports :daily="text" />
      </div>
    </template>
  </section>
</template>
